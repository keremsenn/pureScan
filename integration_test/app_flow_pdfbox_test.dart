import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pure_scan/core/security/temp_file_manager.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';
import 'package:pure_scan/shared/providers/processing_provider.dart';
import 'package:pure_scan/shared/services/pdf_rasterizer_service.dart';
import 'proof_cases.g.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('uygulama akışı: zor PDF, PDFBox ile PDF olarak kalır', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final session = container.read(documentSessionProvider.notifier);

    await session.initSession();
    final dir = container.read(documentSessionProvider).sessionDir!;
    final sourceBytes = base64Decode(caseFiles['iki_altkume_font.pdf']!);
    final source = File(TempFileManager.getSourcePdfPath(dir))
      ..writeAsBytesSync(sourceBytes);

    final doc = await PdfRasterizerService.open(source);
    final pages = await PdfRasterizerService.rasterizePdf(
      doc: doc,
      sessionDir: dir,
    );
    await doc.close();
    session.setPages(pages, sourcePdfPath: source.path);
    expect(container.read(documentSessionProvider).canKeepAsPdf, isTrue);

    final cases = jsonDecode(casesJson) as List;
    final c = cases.firstWhere((e) => e['file'] == 'iki_altkume_font.pdf');
    session.setActivePageIndex(0);
    for (final r in (c['rects']['0'] as List).cast<List>()) {
      session.addRedactionArea(
        Rect.fromLTRB(
          (r[0] as num).toDouble(),
          (r[1] as num).toDouble(),
          (r[2] as num).toDouble(),
          (r[3] as num).toDouble(),
        ),
      );
    }

    final report = await container
        .read(processingProvider.notifier)
        .processDocument(customFileName: 'belge_temizlenmis.pdf');

    expect(report, isNotNull);
    expect(report!.failureMessage, isNull);
    expect(report.isPassed, isTrue);
    expect(report.keepsText, isTrue, reason: 'belge PDF olarak kalmalı');
    expect(
      report.rasterizedPageNumbers,
      isEmpty,
      reason: 'hiçbir sayfa resme düşmemeli',
    );
    expect(report.modeNote, isNull);
    expect(File(report.finalPdfPath).existsSync(), isTrue);

    await session.cancelSession();
  });
}
