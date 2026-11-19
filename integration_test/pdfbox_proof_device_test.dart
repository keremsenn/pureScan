import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pure_scan/shared/services/pdf_structure_inspector.dart';
import 'package:pure_scan/shared/services/vector/pdfbox_redactor.dart';
import 'package:pure_scan/shared/services/vector/pdfium_native.dart';
import 'package:pure_scan/shared/services/vector/vector_redactor.dart';
import 'proof_cases.g.dart';

String pageText(Uint8List pdf, int index) {
  final p = PdfiumNative.load();
  final buf = malloc<Uint8>(pdf.length)..asTypedList(pdf.length).setAll(0, pdf);
  final d = p.loadMemDocument64(buf.cast(), pdf.length, nullptr);
  final page = p.loadPage(d, index);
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

  testWidgets('PDFBox: satır ortasından silme, yazı tipleri korunur', (
    tester,
  ) async {
    final dir = await (await getTemporaryDirectory()).createTemp(
      'pdfbox_proof_',
    );
    final cases = jsonDecode(casesJson) as List;
    for (final e in caseFiles.entries) {
      File('${dir.path}/${e.key}').writeAsBytesSync(base64Decode(e.value));
    }
    final report = <String, dynamic>{};
    var allOk = true;

    for (final c in cases.cast<Map<String, dynamic>>()) {
      final name = c['file'] as String;
      final input = File('${dir.path}/$name');
      final output = File('${dir.path}/cikti_$name');
      if (output.existsSync()) output.deleteSync();
      final order = (c['order'] as List).cast<int>();
      final rects = <int, List<NormRect>>{
        for (final e in (c['rects'] as Map<String, dynamic>).entries)
          int.parse(e.key): [
            for (final r in (e.value as List).cast<List>())
              NormRect(
                (r[0] as num).toDouble(),
                (r[1] as num).toDouble(),
                (r[2] as num).toDouble(),
                (r[3] as num).toDouble(),
              ),
          ],
      };
      const margin = 6 * 72 / 200;

      final started = DateTime.now();
      final result = await PdfBoxRedactor.redact(
        inputPath: input.path,
        outputPath: output.path,
        pageOrder: order,
        rectsBySourcePage: rects,
        marginPt: margin,
      );
      final elapsed = DateTime.now().difference(started).inMilliseconds;
      final problems = <String>[];
      if (!result.ok) {
        problems.add('motor: ${result.error ?? result.unsupportedPages}');
      } else {
        final source = input.readAsBytesSync();
        final pdf = output.readAsBytesSync();
        final rectsByOutput = [
          for (final s in order) rects[s] ?? const <NormRect>[],
        ];
        problems.addAll(
          await Isolate.run(
            () => VectorRedactor.checkRedactedAreas(
              pdf: pdf,
              rectsByOutputPage: rectsByOutput,
              rasterizedOutputPages: const {},
              marginPt: margin,
            ),
          ),
        );
        problems.addAll(
          await Isolate.run(
            () => VectorRedactor.compareKeptText(
              source: source,
              output: pdf,
              pageOrder: order,
              rectsBySourcePage: rects,
              marginPt: margin,
            ),
          ),
        );
        problems.addAll(
          PdfStructureInspector.inspect(pdf, keepsText: true).problems,
        );
        for (final e in (c['secrets'] as Map<String, dynamic>).entries) {
          final k = order.indexOf(int.parse(e.key));
          final text = pageText(pdf, k);
          for (final secret in (e.value as List).cast<String>()) {
            if (text.contains(secret)) {
              problems.add('sayfa ${k + 1}: "$secret" hâlâ metinde');
            }
          }
        }
      }
      report[name] = {
        'ok': problems.isEmpty,
        'ms': elapsed,
        'problems': problems,
      };
      if (output.existsSync() &&
          (name == 'iki_altkume_font.pdf' ||
              name == 'resim_logo.pdf' ||
              name == 'antet_blok.pdf' ||
              name == 'gomulu_font.pdf')) {
        final b64 = base64Encode(output.readAsBytesSync());
        debugPrintSynchronously('CIKTI_BASLA $name');
        for (var i = 0; i < b64.length; i += 800) {
          final end = i + 800 > b64.length ? b64.length : i + 800;
          debugPrintSynchronously('CIKTI_PARCA ${b64.substring(i, end)}');
        }
        debugPrintSynchronously('CIKTI_BITTI $name');
      }
      allOk &= problems.isEmpty;
    }

    debugPrintSynchronously('RAPOR ${jsonEncode(report)}');
    expect(
      allOk,
      isTrue,
      reason: const JsonEncoder.withIndent('  ').convert(report),
    );
  });
}
