import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/security/privacy_logger.dart';
import '../../core/security/temp_file_manager.dart';
import '../models/redaction_area.dart';
import '../models/scanned_page.dart';
import '../models/verification_report.dart';
import '../services/clean_pdf_builder_service.dart';
import '../services/output_verifier_service.dart';
import '../services/pixel_redactor_service.dart';
import '../services/vector/pdfbox_redactor.dart';
import '../services/vector/vector_redactor.dart';
import '../services/vector_output_verifier_service.dart';
import 'document_session_provider.dart';

enum ProcessingPhase {
  idle,
  redactingPixels,
  buildingPdf,
  verifyingOutput,
  completed,
  failed,
}

class ProcessingState {
  final ProcessingPhase phase;
  final double progress;
  final String statusMessage;
  final VerificationReport? verificationReport;
  final String? errorMessage;

  const ProcessingState({
    this.phase = ProcessingPhase.idle,
    this.progress = 0.0,
    this.statusMessage = '',
    this.verificationReport,
    this.errorMessage,
  });

  bool get isProcessing =>
      phase == ProcessingPhase.redactingPixels ||
      phase == ProcessingPhase.buildingPdf ||
      phase == ProcessingPhase.verifyingOutput;

  bool get isSuccess =>
      phase == ProcessingPhase.completed &&
      verificationReport?.isPassed == true;
}

class ProcessingNotifier extends Notifier<ProcessingState> {
  @override
  ProcessingState build() => const ProcessingState();

  Future<VerificationReport?> processDocument({String? customFileName}) async {
    state = const ProcessingState();
    final session = ref.read(documentSessionProvider);
    String? modeNote;
    if (session.canKeepAsPdf && session.sessionDir != null) {
      final report = await _processKeepingPdf(session, customFileName);
      if (report != null) return report;
      modeNote =
          'Belge PDF olarak güvenle korunamadığı için sayfalar görüntüye çevrildi.';
    } else if (session.keepAsPdfBlocker != null) {
      modeNote =
          '${session.keepAsPdfBlocker} belge görüntü olarak oluşturuldu.';
    }
    return _processAsImages(customFileName: customFileName, modeNote: modeNote);
  }

  Future<VerificationReport?> _processKeepingPdf(
    SessionState session,
    String? customFileName,
  ) async {
    final sessionDir = session.sessionDir!;
    final pages = List<ScannedPage>.of(session.pages);
    final redactions = Map<String, List<RedactionArea>>.of(
      session.redactionsMap,
    );
    File? partFile;
    try {
      state = const ProcessingState(
        phase: ProcessingPhase.redactingPixels,
        progress: 0.25,
        statusMessage: "Seçilen alanlardaki içerik PDF'ten siliniyor...",
      );
      final source = await File(session.sourcePdfPath!).readAsBytes();
      final order = [for (final p in pages) p.sourcePageIndex!];
      final rects = <int, List<NormRect>>{
        for (final p in pages)
          p.sourcePageIndex!: [
            for (final a in redactions[p.id] ?? const <RedactionArea>[])
              NormRect(
                a.normalizedRect.left,
                a.normalizedRect.top,
                a.normalizedRect.right,
                a.normalizedRect.bottom,
              ),
          ],
      };
      final request = VectorRedactionRequest(
        source: source,
        password: session.sourcePdfPassword,
        pageOrder: order,
        rectsBySourcePage: rects,
        marginPt:
            AppConstants.redactionSecurityMarginPx *
            72 /
            AppConstants.defaultRenderDpi,
        fallbackDpi: AppConstants.defaultRenderDpi,
      );

      state = const ProcessingState(
        phase: ProcessingPhase.buildingPdf,
        progress: 0.55,
        statusMessage: 'Yeni PDF oluşturuluyor...',
      );

      final pdfBoxPart = File(TempFileManager.getPartialPdfPath(sessionDir));
      final viaPdfBox = await _tryPdfBox(
        session: session,
        output: pdfBoxPart,
        order: order,
        rects: rects,
        margin: request.marginPt,
        pages: pages,
        redactions: redactions,
        source: source,
      );
      if (viaPdfBox != null) {
        partFile = pdfBoxPart;
        return await _finish(partFile, viaPdfBox, sessionDir, customFileName);
      }

      final result = await Isolate.run(() => VectorRedactor.redact(request));

      partFile = File(TempFileManager.getPartialPdfPath(sessionDir));
      await partFile.writeAsBytes(result.pdf, flush: true);

      state = const ProcessingState(
        phase: ProcessingPhase.verifyingOutput,
        progress: 0.85,
        statusMessage:
            'Kaydedilen dosya üzerinde zorunlu kontroller yapılıyor...',
      );
      final rasterized = <int>{
        for (var k = 0; k < order.length; k++)
          if (result.rasterizedPages.containsKey(order[k])) k,
      };
      final report = await VectorOutputVerifierService.verify(
        file: partFile,
        pages: pages,
        redactionsMap: redactions,
        rasterizedOutputPages: rasterized,
        sourcePdf: source,
        sourcePassword: session.sourcePdfPassword,
      );
      if (!report.isPassed) {
        PrivacyLogger.logError('PDF_MODE_VERIFICATION_FAILED');
        await _deleteQuietly(partFile);
        return null;
      }
      return await _finish(partFile, report, sessionDir, customFileName);
    } catch (e) {
      PrivacyLogger.logError('PDF_MODE_FAILED', e);
      if (partFile != null) await _deleteQuietly(partFile);
      return null;
    }
  }

  Future<VerificationReport?> _tryPdfBox({
    required SessionState session,
    required File output,
    required List<int> order,
    required Map<int, List<NormRect>> rects,
    required double margin,
    required List<ScannedPage> pages,
    required Map<String, List<RedactionArea>> redactions,
    required Uint8List source,
  }) async {
    try {
      final result = await PdfBoxRedactor.redact(
        inputPath: session.sourcePdfPath!,
        outputPath: output.path,
        password: session.sourcePdfPassword,
        pageOrder: order,
        rectsBySourcePage: rects,
        marginPt: margin,
      );
      if (!result.ok || !await output.exists()) {
        PrivacyLogger.logInfo('PDFBOX_NOT_APPLICABLE');
        await _deleteQuietly(output);
        return null;
      }
      state = const ProcessingState(
        phase: ProcessingPhase.verifyingOutput,
        progress: 0.85,
        statusMessage:
            'Kaydedilen dosya üzerinde zorunlu kontroller yapılıyor...',
      );
      final report = await VectorOutputVerifierService.verify(
        file: output,
        pages: pages,
        redactionsMap: redactions,
        rasterizedOutputPages: const {},
        sourcePdf: source,
        sourcePassword: session.sourcePdfPassword,
      );
      if (!report.isPassed) {
        PrivacyLogger.logError('PDFBOX_VERIFICATION_FAILED');
        await _deleteQuietly(output);
        return null;
      }
      return report;
    } catch (e) {
      PrivacyLogger.logError('PDFBOX_FAILED', e);
      await _deleteQuietly(output);
      return null;
    }
  }

  Future<VerificationReport> _finish(
    File partFile,
    VerificationReport report,
    Directory sessionDir,
    String? customFileName,
  ) async {
    final finalPath = await TempFileManager.getVerifiedPdfPath(
      sessionDir,
      customFileName ?? AppConstants.defaultOutputFileName,
    );
    final finalFile = File(finalPath);
    if (await finalFile.exists()) await finalFile.delete();
    await partFile.rename(finalPath);
    final done = report.withPath(finalPath);
    state = ProcessingState(
      phase: ProcessingPhase.completed,
      progress: 1.0,
      statusMessage: 'Kontroller tamamlandı.',
      verificationReport: done,
    );
    return done;
  }

  Future<VerificationReport?> _processAsImages({
    String? customFileName,
    String? modeNote,
  }) async {
    final session = ref.read(documentSessionProvider);
    final sessionDir = session.sessionDir;
    final pages = List.of(session.pages);
    final redactions = Map.of(session.redactionsMap);

    if (sessionDir == null || pages.isEmpty) {
      state = const ProcessingState(
        phase: ProcessingPhase.failed,
        errorMessage: 'İşlenecek sayfa bulunamadı.',
      );
      return null;
    }

    File? partFile;
    try {
      state = const ProcessingState(
        phase: ProcessingPhase.redactingPixels,
        progress: 0.25,
        statusMessage:
            'Seçilen alanlardaki pikseller düz siyahla değiştiriliyor...',
      );
      final cleanImagesMap =
          await PixelRedactorService.applyRedactionsToAllPages(
            pages: pages,
            redactionsMap: redactions,
            sessionDir: sessionDir,
          );

      state = const ProcessingState(
        phase: ProcessingPhase.buildingPdf,
        progress: 0.55,
        statusMessage: 'Temiz görüntülerden yeni PDF oluşturuluyor...',
      );
      partFile = await CleanPdfBuilderService.buildCleanPdf(
        pages: pages,
        cleanImagesMap: cleanImagesMap,
        outputPartPath: TempFileManager.getPartialPdfPath(sessionDir),
      );

      state = const ProcessingState(
        phase: ProcessingPhase.verifyingOutput,
        progress: 0.85,
        statusMessage:
            'Kaydedilen dosya üzerinde zorunlu kontroller yapılıyor...',
      );
      final partReport = await OutputVerifierService.verifyOutputPdf(
        generatedPdfFile: partFile,
        expectedPages: pages,
        redactionsMap: redactions,
        cleanImagesMap: cleanImagesMap,
      );

      for (final f in cleanImagesMap.values) {
        try {
          await f.delete();
        } catch (_) {}
      }

      if (!partReport.isPassed) {
        await _deleteQuietly(partFile);
        state = ProcessingState(
          phase: ProcessingPhase.failed,
          progress: 1.0,
          errorMessage:
              partReport.failureMessage ??
              'Dosya kontrol edilemedi, paylaşım yapılmadı.',
        );
        PrivacyLogger.logError('PIPELINE_FAILED_AT_VERIFICATION');
        return partReport;
      }

      final finalPath = await TempFileManager.getVerifiedPdfPath(
        sessionDir,
        customFileName ?? 'belge_temizlenmis.pdf',
      );
      final finalFile = File(finalPath);
      if (await finalFile.exists()) await finalFile.delete();
      await partFile.rename(finalPath);

      final withPath = partReport.withPath(finalPath);
      final report = modeNote == null
          ? withPath
          : withPath.withModeNote(modeNote);
      state = ProcessingState(
        phase: ProcessingPhase.completed,
        progress: 1.0,
        statusMessage: 'Kontroller tamamlandı.',
        verificationReport: report,
      );
      return report;
    } catch (e) {
      PrivacyLogger.logError('PIPELINE_EXCEPTION', e);
      if (partFile != null) await _deleteQuietly(partFile);
      state = ProcessingState(
        phase: ProcessingPhase.failed,
        progress: 1.0,
        errorMessage: _userMessage(e),
      );
      return null;
    }
  }

  static String _userMessage(Object e) {
    if (e is FileSystemException) {
      return 'Dosya yazılamadı. Cihazda yeterli boş alan olduğundan emin olun.';
    }
    final text = e.toString().replaceFirst('Exception: ', '');
    return text.length > 200
        ? 'İşlem sırasında beklenmeyen bir hata oluştu.'
        : text;
  }

  static Future<void> _deleteQuietly(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  void reset() {
    state = const ProcessingState();
  }
}

final processingProvider =
    NotifierProvider<ProcessingNotifier, ProcessingState>(
      ProcessingNotifier.new,
    );
