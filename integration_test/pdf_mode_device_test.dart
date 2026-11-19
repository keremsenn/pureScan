import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui';
import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pure_scan/core/constants/app_constants.dart';
import 'package:pure_scan/shared/models/redaction_area.dart';
import 'package:pure_scan/shared/services/pdf_rasterizer_service.dart';
import 'package:pure_scan/shared/services/vector/pdfium_native.dart';
import 'package:pure_scan/shared/services/vector/vector_redactor.dart';
import 'package:pure_scan/shared/services/vector_output_verifier_service.dart';

const pageW = 595.0;
const pageH = 842.0;

Future<Uint8List> buildSource() async {
  final doc = pw.Document(
    author: 'YAZAR-SIRRI-1199',
    title: 'BASLIK-SIRRI-2288',
  );
  final pixels = img.Image(width: 120, height: 80, numChannels: 3);
  img.fill(pixels, color: img.ColorRgb8(200, 30, 30));
  img.fillRect(
    pixels,
    x1: 0,
    y1: 0,
    x2: 59,
    y2: 79,
    color: img.ColorRgb8(30, 30, 200),
  );
  final picture = pw.MemoryImage(img.encodePng(pixels));
  const style = pw.TextStyle(fontSize: 14);
  doc.addPage(
    pw.Page(
      pageFormat: const PdfPageFormat(pageW, pageH),
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Stack(
        children: [
          pw.Positioned(
            left: 72,
            top: 100,
            child: pw.Text('Hesap No:', style: style),
          ),
          pw.Positioned(
            left: 160,
            top: 100,
            child: pw.Text('DENEME-GIZLI-8472', style: style),
          ),
          pw.Positioned(
            left: 340,
            top: 100,
            child: pw.Text('kalan', style: style),
          ),
          pw.Positioned(
            left: 72,
            top: 140,
            child: pw.Text('Bu satir tamamen kalacak.', style: style),
          ),
          pw.Positioned(
            left: 72,
            top: 300,
            child: pw.SizedBox(
              width: 180,
              height: 120,
              child: pw.Image(picture, fit: pw.BoxFit.fill),
            ),
          ),
        ],
      ),
    ),
  );
  doc.addPage(
    pw.Page(
      pageFormat: const PdfPageFormat(pageW, pageH),
      build: (_) => pw.Text('Ikinci sayfa: dokunulmayacak metin', style: style),
    ),
  );
  return doc.save();
}

String textOf(Uint8List pdf, int pageIndex) {
  final p = PdfiumNative.load();
  final buf = malloc<Uint8>(pdf.length)..asTypedList(pdf.length).setAll(0, pdf);
  final d = p.loadMemDocument64(buf.cast(), pdf.length, nullptr);
  final page = p.loadPage(d, pageIndex);
  final tp = p.textLoadPage(page);
  final sb = StringBuffer();
  for (var i = 0; i < p.textCountChars(tp); i++) {
    sb.writeCharCode(p.textGetUnicode(tp, i));
  }
  p.textClosePage(tp);
  p.closePage(page);
  p.closeDocument(d);
  malloc.free(buf);
  return sb.toString();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'PDF modu telefonda: seçilen alan silinir, kalan yazı seçilebilir kalır',
    (tester) async {
      final dir = await (await getTemporaryDirectory()).createTemp(
        'pdf_mode_device_',
      );
      try {
        final sourceBytes = await buildSource();
        final sourceFile = File('${dir.path}/kaynak.pdf')
          ..writeAsBytesSync(sourceBytes);

        final doc = await PdfRasterizerService.open(sourceFile);
        final pages = await PdfRasterizerService.rasterizePdf(
          doc: doc,
          sessionDir: dir,
        );
        await doc.close();
        expect(pages.length, 2);

        Rect norm(double l, double t, double r, double b) =>
            Rect.fromLTRB(l / pageW, t / pageH, r / pageW, b / pageH);
        final areas = [
          RedactionArea(
            id: 'a1',
            pageId: pages[0].id,
            normalizedRect: norm(156, 96, 320, 120),
            createdAt: DateTime(2026),
          ),
          RedactionArea(
            id: 'a2',
            pageId: pages[0].id,
            normalizedRect: norm(165, 300, 252, 420),
            createdAt: DateTime(2026),
          ),
        ];
        final redactions = {pages[0].id: areas};

        final margin =
            AppConstants.redactionSecurityMarginPx *
            72 /
            AppConstants.defaultRenderDpi;
        final request = VectorRedactionRequest(
          source: sourceBytes,
          pageOrder: const [0, 1],
          rectsBySourcePage: {
            0: [
              for (final a in areas)
                NormRect(
                  a.normalizedRect.left,
                  a.normalizedRect.top,
                  a.normalizedRect.right,
                  a.normalizedRect.bottom,
                ),
            ],
          },
          marginPt: margin,
        );
        final result = await Isolate.run(() => VectorRedactor.redact(request));
        expect(
          result.rasterizedPages,
          isEmpty,
          reason: 'sayfa görüntüye düşmemeli',
        );

        final out = File('${dir.path}/cikti.pdf')..writeAsBytesSync(result.pdf);
        final page0 = textOf(result.pdf, 0);
        final page1 = textOf(result.pdf, 1);
        expect(page0.contains('DENEME-GIZLI-8472'), isFalse);
        expect(page0.contains('Hesap No:'), isTrue);
        expect(page0.contains('kalan'), isTrue);
        expect(page0.contains('Bu satir tamamen kalacak.'), isTrue);
        expect(page1.contains('Ikinci sayfa: dokunulmayacak metin'), isTrue);

        final report = await VectorOutputVerifierService.verify(
          file: out,
          pages: pages,
          redactionsMap: redactions,
          rasterizedOutputPages: const {},
        );
        expect(report.failureMessage, isNull);
        expect(report.isPassed, isTrue);
        expect(report.keepsText, isTrue);
        expect(report.totalAreasVerified, 2);
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );
}
