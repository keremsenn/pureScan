import 'package:flutter/services.dart';
import 'vector_redactor.dart';

class PdfBoxResult {
  final bool ok;
  final Map<int, String> unsupportedPages;
  final String? error;
  const PdfBoxResult({
    required this.ok,
    this.unsupportedPages = const {},
    this.error,
  });
}

class PdfBoxRedactor {
  PdfBoxRedactor._();

  static const _channel = MethodChannel('purescan/pdfbox');

  static Future<PdfBoxResult> redact({
    required String inputPath,
    required String outputPath,
    required List<int> pageOrder,
    required Map<int, List<NormRect>> rectsBySourcePage,
    required double marginPt,
    String? password,
  }) async {
    final reply = await _channel.invokeMapMethod<String, dynamic>('redact', {
      'input': inputPath,
      'output': outputPath,
      'password': password,
      'order': pageOrder,
      'margin': marginPt,
      'rects': {
        for (final e in rectsBySourcePage.entries)
          '${e.key}': [
            for (final r in e.value) [r.left, r.top, r.right, r.bottom],
          ],
      },
    });
    final unsupported = <int, String>{
      for (final e in ((reply?['unsupported'] as Map?) ?? const {}).entries)
        int.parse('${e.key}'): '${e.value}',
    };
    return PdfBoxResult(
      ok: reply?['ok'] == true,
      unsupportedPages: unsupported,
      error: reply?['error'] as String?,
    );
  }
}
