import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx_engine/pdfrx_engine.dart';
import 'package:pure_scan/shared/services/pdf_structure_inspector.dart';
import 'package:pure_scan/shared/services/vector/pdfium_native.dart';
import 'package:pure_scan/shared/services/vector/vector_redactor.dart';

String pageText(PdfiumNative p, Uint8List pdf, int index) {
  final buf = malloc<Uint8>(pdf.length)..asTypedList(pdf.length).setAll(0, pdf);
  final doc = p.loadMemDocument64(buf.cast(), pdf.length, nullptr);
  final page = p.loadPage(doc, index);
  final tp = p.textLoadPage(page);
  final sb = StringBuffer();
  for (var i = 0; i < p.textCountChars(tp); i++) {
    sb.writeCharCode(p.textGetUnicode(tp, i));
  }
  p.textClosePage(tp);
  p.closePage(page);
  p.closeDocument(doc);
  malloc.free(buf);
  return sb.toString();
}

int pageCount(PdfiumNative p, Uint8List pdf) {
  final buf = malloc<Uint8>(pdf.length)..asTypedList(pdf.length).setAll(0, pdf);
  final doc = p.loadMemDocument64(buf.cast(), pdf.length, nullptr);
  final n = p.getPageCount(doc);
  p.closeDocument(doc);
  malloc.free(buf);
  return n;
}

void main() {
  late PdfiumNative pdfium;
  late List<dynamic> fixtures;
  final outDir = Directory('build/vector_test_out')
    ..createSync(recursive: true);

  setUpAll(() async {
    await pdfrxInitialize();
    pdfium = PdfiumNative.load(modulePath: Pdfrx.pdfiumModulePath);
    fixtures =
        jsonDecode(
              File('test/fixtures/redaction/fixtures.json').readAsStringSync(),
            )
            as List;
  });

  NormRect rectOf(List<dynamic> r) => NormRect(
    (r[0] as num).toDouble(),
    (r[1] as num).toDouble(),
    (r[2] as num).toDouble(),
    (r[3] as num).toDouble(),
  );

  for (final name in ['standart_font.pdf', 'gomulu_font.pdf']) {
    test(
      '$name: seçilen alanlar silinir, geri kalan gerçek PDF olarak kalır',
      () {
        final fx =
            fixtures.firstWhere((f) => f['file'] == name)
                as Map<String, dynamic>;
        final source = File('test/fixtures/redaction/$name').readAsBytesSync();
        final rects = (fx['redactions_page0'] as Map<String, dynamic>).values
            .map((r) => rectOf(r as List))
            .toList();

        final result = VectorRedactor.redact(
          VectorRedactionRequest(
            source: source,
            pageOrder: const [0, 1],
            rectsBySourcePage: {0: rects},
            modulePath: Pdfrx.pdfiumModulePath,
          ),
        );
        File('${outDir.path}/$name').writeAsBytesSync(result.pdf);

        final inspection = PdfStructureInspector.inspect(
          result.pdf,
          keepsText: true,
        );
        expect(
          inspection.problems,
          isEmpty,
          reason: 'yapı incelemesi temiz olmalı',
        );
        final areaProblems = VectorRedactor.checkRedactedAreas(
          pdf: result.pdf,
          rectsByOutputPage: [rects, const []],
          rasterizedOutputPages: const {},
          modulePath: Pdfrx.pdfiumModulePath,
        );
        expect(
          areaProblems,
          isEmpty,
          reason: 'seçilen alanlarda metin veya görüntü kalmamalı',
        );
        final original = PdfStructureInspector.inspect(source, keepsText: true);
        expect(
          original.isClean,
          isFalse,
          reason: 'kaynakta belge bilgisi var, kontrol bunu yakalamalı',
        );

        expect(
          result.rasterizedPages,
          isEmpty,
          reason: 'sayfa görüntüye düşmemeli',
        );
        expect(pageCount(pdfium, result.pdf), 2);

        final p0 = pageText(pdfium, result.pdf, 0);
        final p1 = pageText(pdfium, result.pdf, 1);
        for (final secret in (fx['secrets_removed'] as List).cast<String>()) {
          expect(
            p0.contains(secret),
            isFalse,
            reason: '1. sayfada "$secret" kalmamalı',
          );
        }
        String flat(String s) => s.replaceAll(RegExp(r'\s'), '');
        for (final kept in (fx['texts_kept_page0'] as List).cast<String>()) {
          expect(
            flat(p0).contains(flat(kept)),
            isTrue,
            reason: '1. sayfada "$kept" seçilebilir kalmalı',
          );
        }
        for (final kept in (fx['texts_kept_page1'] as List).cast<String>()) {
          expect(
            flat(p1).contains(flat(kept)),
            isTrue,
            reason: '2. sayfa dokunulmadan kalmalı',
          );
        }
        final latin = latin1.decode(result.pdf, allowInvalid: true);
        for (final secret in (fx['metadata_secrets'] as List).cast<String>()) {
          expect(
            latin.contains(secret),
            isFalse,
            reason: 'belge bilgisi taşınmamalı',
          );
        }
      },
    );
  }
}
