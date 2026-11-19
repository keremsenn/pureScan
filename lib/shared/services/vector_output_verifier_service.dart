import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:pdfx/pdfx.dart';
import '../../core/constants/app_constants.dart';
import '../../core/security/privacy_logger.dart';
import '../../core/utils/file_utils.dart';
import '../models/redaction_area.dart';
import '../models/scanned_page.dart';
import '../models/verification_report.dart';
import 'output_verifier_service.dart';
import 'pdf_structure_inspector.dart';
import 'pixel_redactor_service.dart';
import 'vector/vector_redactor.dart';

class VectorOutputVerifierService {
  VectorOutputVerifierService._();

  static const double _contentTolerance = 14.0;

  static Future<VerificationReport> verify({
    required File file,
    required List<ScannedPage> pages,
    required Map<String, List<RedactionArea>> redactionsMap,
    required Set<int> rasterizedOutputPages,
    String? pdfiumModulePath,
    Uint8List? sourcePdf,
    String? sourcePassword,
  }) async {
    final path = file.path;
    if (!await file.exists()) {
      return _fail(path, 'Oluşturulan PDF dosyası diskte bulunamadı.');
    }
    final bytes = await file.readAsBytes();
    final sha = FileUtils.sha256OfBytes(bytes);
    final size = bytes.length;

    final inspection = PdfStructureInspector.inspect(bytes, keepsText: true);
    if (!inspection.isClean) {
      return _fail(path, inspection.problems.first, sha: sha, size: size);
    }
    if (inspection.pageObjectCount != pages.length) {
      return _fail(
        path,
        'Dosya yapısındaki sayfa sayısı beklenenle eşleşmiyor.',
        sha: sha,
        size: size,
      );
    }

    final rectsByPage = [
      for (final p in pages)
        [
          for (final a in redactionsMap[p.id] ?? const <RedactionArea>[])
            NormRect(
              a.normalizedRect.left,
              a.normalizedRect.top,
              a.normalizedRect.right,
              a.normalizedRect.bottom,
            ),
        ],
    ];
    final margin =
        AppConstants.redactionSecurityMarginPx *
        72 /
        AppConstants.defaultRenderDpi;
    final areaProblems = await Isolate.run(
      () => VectorRedactor.checkRedactedAreas(
        pdf: bytes,
        rectsByOutputPage: rectsByPage,
        rasterizedOutputPages: rasterizedOutputPages,
        marginPt: margin,
        modulePath: pdfiumModulePath,
      ),
    );
    if (areaProblems.isNotEmpty) {
      PrivacyLogger.logError('VECTOR_AREA_CHECK_FAILED');
      return _fail(path, areaProblems.first, sha: sha, size: size);
    }
    if (sourcePdf != null) {
      final order = [for (final p in pages) p.sourcePageIndex ?? -1];
      if (order.contains(-1)) {
        return _fail(path, 'Kaynak sayfa bilgisi eksik.', sha: sha, size: size);
      }
      final rectsBySource = <int, List<NormRect>>{
        for (var k = 0; k < pages.length; k++) order[k]: rectsByPage[k],
      };
      final keptProblems = await Isolate.run(
        () => VectorRedactor.compareKeptText(
          source: sourcePdf,
          output: bytes,
          pageOrder: order,
          rectsBySourcePage: rectsBySource,
          marginPt: margin,
          skipOutputPages: rasterizedOutputPages,
          password: sourcePassword,
          modulePath: pdfiumModulePath,
        ),
      );
      if (keptProblems.isNotEmpty) {
        PrivacyLogger.logError('VECTOR_KEPT_TEXT_FAILED');
        return _fail(path, keptProblems.first, sha: sha, size: size);
      }
    }

    var totalAreas = 0;
    PdfDocument? doc;
    try {
      doc = await PdfDocument.openFile(path);
      if (doc.pagesCount != pages.length) {
        return _fail(path, 'Sayfa sayısı eşleşmedi.', sha: sha, size: size);
      }
      for (var i = 0; i < pages.length; i++) {
        final expected = pages[i];
        final page = await doc.getPage(i + 1);
        try {
          final expectedW =
              expected.width *
              72 /
              (expected.sourceDpi ?? AppConstants.defaultRenderDpi);
          final expectedH =
              expected.height *
              72 /
              (expected.sourceDpi ?? AppConstants.defaultRenderDpi);
          if ((page.width - expectedW).abs() > 2.5 ||
              (page.height - expectedH).abs() > 2.5) {
            return _fail(
              path,
              'Sayfa ${i + 1} boyutu beklenenle eşleşmiyor.',
              sha: sha,
              size: size,
            );
          }

          final areas = redactionsMap[expected.id] ?? const <RedactionArea>[];
          final source = img.decodeImage(
            await File(expected.currentImagePath).readAsBytes(),
          );
          if (source == null) {
            return _fail(
              path,
              'Sayfa ${i + 1} karşılaştırma görüntüsü okunamadı.',
              sha: sha,
              size: size,
            );
          }
          final expectedImage = PixelRedactorService.redactImage(source, areas);

          final rendered = await _render(page, expected.width, expected.height);
          if (rendered == null) {
            return _fail(
              path,
              'Sayfa ${i + 1} okunamadı.',
              sha: sha,
              size: size,
            );
          }
          const thumbW = 64;
          final thumbH = max(
            1,
            (expectedImage.height * thumbW / expectedImage.width).round(),
          );
          img.Image shrink(img.Image source) => img.copyResize(
            source,
            width: thumbW,
            height: thumbH,
            interpolation: img.Interpolation.average,
          );
          if (OutputVerifierService.meanAbsDifference(
                shrink(rendered),
                shrink(expectedImage),
              ) >
              _contentTolerance) {
            return _fail(
              path,
              'Sayfa ${i + 1} içeriği veya sırası beklenenle eşleşmiyor.',
              sha: sha,
              size: size,
            );
          }

          if (areas.isEmpty) continue;
          final inset = max(
            3,
            (max(expected.width, expected.height) * 0.003).ceil(),
          );
          for (final area in areas) {
            if (!OutputVerifierService.isAreaSolidBlack(
              rendered,
              area,
              inset: inset,
            )) {
              return _fail(
                path,
                'Sayfa ${i + 1}: seçilen alan görüntüleyicide siyah görünmüyor.',
                sha: sha,
                size: size,
              );
            }
          }
          totalAreas += areas.length;
        } finally {
          await page.close();
        }
      }
    } catch (e) {
      PrivacyLogger.logError('VECTOR_VERIFY_ENGINE_FAIL', e);
      return _fail(
        path,
        'Dosya bağımsız PDF motoru ile doğrulanamadı.',
        sha: sha,
        size: size,
      );
    } finally {
      try {
        await doc?.close();
      } catch (_) {}
    }

    if (await FileUtils.computeSha256(file) != sha) {
      return _fail(path, 'Dosya doğrulama sırasında değişti.');
    }

    return VerificationReport(
      canOpen: true,
      pageCountMatch: true,
      expectedPages: pages.length,
      actualPages: pages.length,
      redactedAreasAreSolidBlack: true,
      totalAreasVerified: totalAreas,
      noTextLayer: true,
      noHiddenAttachments: true,
      sha256Digest: sha,
      finalPdfPath: path,
      fileSize: size,
      keepsText: true,
      rasterizedPageNumbers: [
        for (final k in rasterizedOutputPages.toList()..sort()) k + 1,
      ],
    );
  }

  static Future<img.Image?> _render(PdfPage page, int width, int height) async {
    final r = await page.render(
      width: width.toDouble(),
      height: height.toDouble(),
      format: PdfPageImageFormat.png,
      backgroundColor: '#FFFFFF',
    );
    if (r == null) return null;
    final decoded = img.decodePng(r.bytes);
    if (decoded == null) return null;
    if (decoded.width != width || decoded.height != height) {
      return img.copyResize(
        decoded,
        width: width,
        height: height,
        interpolation: img.Interpolation.nearest,
      );
    }
    return decoded;
  }

  static VerificationReport _fail(
    String path,
    String message, {
    String sha = '',
    int size = 0,
  }) {
    PrivacyLogger.logWarning('VECTOR_VERIFICATION_REJECTED');
    return VerificationReport(
      canOpen: false,
      pageCountMatch: false,
      expectedPages: 0,
      actualPages: 0,
      redactedAreasAreSolidBlack: false,
      totalAreasVerified: 0,
      noTextLayer: false,
      noHiddenAttachments: false,
      sha256Digest: sha,
      finalPdfPath: path,
      fileSize: size,
      failureMessage: message,
      keepsText: true,
    );
  }
}
