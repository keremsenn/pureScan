import 'dart:ffi';
import 'dart:math';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'pdfium_native.dart';

class NormRect {
  final double left;
  final double top;
  final double right;
  final double bottom;
  const NormRect(this.left, this.top, this.right, this.bottom);
}

class PdfBox {
  final double left;
  final double bottom;
  final double right;
  final double top;
  const PdfBox(this.left, this.bottom, this.right, this.top);

  bool intersects(PdfBox o) =>
      left < o.right && right > o.left && bottom < o.top && top > o.bottom;

  bool containsBox(PdfBox o, [double tol = 0.01]) =>
      o.left >= left - tol &&
      o.right <= right + tol &&
      o.bottom >= bottom - tol &&
      o.top <= top + tol;

  PdfBox inflate(double d) => PdfBox(left - d, bottom - d, right + d, top + d);

  double get width => right - left;
  double get height => top - bottom;
}

class VectorRedactionRequest {
  final Uint8List source;
  final String? password;
  final List<int> pageOrder;
  final Map<int, List<NormRect>> rectsBySourcePage;
  final double marginPt;
  final double fallbackDpi;
  final String? modulePath;

  const VectorRedactionRequest({
    required this.source,
    required this.pageOrder,
    required this.rectsBySourcePage,
    this.password,
    this.marginPt = 2.0,
    this.fallbackDpi = 200,
    this.modulePath,
  });
}

class VectorRedactionResult {
  final Uint8List pdf;
  final Map<int, String> rasterizedPages;
  const VectorRedactionResult({
    required this.pdf,
    required this.rasterizedPages,
  });
}

class VectorRedactionException implements Exception {
  final String message;
  const VectorRedactionException(this.message);
  @override
  String toString() => message;
}

class _PageFallback implements Exception {
  final String reason;
  const _PageFallback(this.reason);
}

class _CharInfo {
  final int code;
  final PdfBox box;
  final double originX;
  final double originY;
  const _CharInfo(this.code, this.box, this.originX, this.originY);
}

class VectorRedactor {
  VectorRedactor._(this._p);

  final PdfiumNative _p;

  static const _maxSimplePathSegments = 12;
  static const _invisibleRenderModes = {3, 7};

  static VectorRedactionResult redact(VectorRedactionRequest req) {
    final p = PdfiumNative.load(modulePath: req.modulePath);
    final redactor = VectorRedactor._(p);
    var forced = <int, String>{};
    for (var attempt = 0; attempt < 2; attempt++) {
      final run = redactor._run(req, forced);
      final failed = redactor._verifySaved(
        run.pdf,
        req,
        run.rasterizedPages,
        run.expected,
      );
      if (failed.isEmpty) {
        return VectorRedactionResult(
          pdf: run.pdf,
          rasterizedPages: run.rasterizedPages,
        );
      }
      forced = {...run.rasterizedPages, ...failed};
    }
    throw const VectorRedactionException('Kaydedilen dosya doğrulanamadı.');
  }

  _RunOutput _run(VectorRedactionRequest req, Map<int, String> forced) {
    final src = _NativeDoc.open(_p, req.source, req.password);
    final fresh = _NativeDoc.open(_p, req.source, req.password);
    final dest = _p.createNewDocument();
    final fallbacks = <int, String>{...forced};
    final expected = <int, String>{};
    _currentDoc = src.handle;
    try {
      final pageCount = _p.getPageCount(src.handle);
      for (final s in req.pageOrder) {
        if (s < 0 || s >= pageCount) {
          throw const VectorRedactionException('Geçersiz sayfa sırası.');
        }
      }

      final cleanedSourcePages = <int>{};
      for (final s in req.pageOrder.toSet()) {
        if (fallbacks.containsKey(s)) continue;
        final rects = req.rectsBySourcePage[s] ?? const <NormRect>[];
        try {
          expected[s] = _cleanSourcePage(src.handle, s, rects, req.marginPt);
          cleanedSourcePages.add(s);
        } on _PageFallback catch (f) {
          fallbacks[s] = f.reason;
        }
      }

      for (var k = 0; k < req.pageOrder.length; k++) {
        final s = req.pageOrder[k];
        if (fallbacks.containsKey(s)) {
          _insertRasterPage(
            fresh.handle,
            s,
            dest,
            k,
            req.rectsBySourcePage[s] ?? const [],
            req.fallbackDpi,
            req.marginPt,
          );
        } else {
          final idx = calloc<Int32>()..value = s;
          final ok = _p.importPagesByIndex(dest, src.handle, idx, 1, k);
          calloc.free(idx);
          if (ok == 0) {
            throw const VectorRedactionException(
              'Sayfa yeni belgeye aktarılamadı.',
            );
          }
        }
      }

      if (_p.getPageCount(dest) != req.pageOrder.length) {
        throw const VectorRedactionException(
          'Çıktı sayfa sayısı beklenenle eşleşmiyor.',
        );
      }

      final bytes = _save(dest);
      return _RunOutput(bytes, fallbacks, expected);
    } finally {
      _currentDoc = null;
      _p.closeDocument(dest);
      fresh.close();
      src.close();
    }
  }

  List<PdfBox> _toPdfBoxes(Handle page, List<NormRect> rects, double margin) {
    final w = _p.pageWidth(page);
    final h = _p.pageHeight(page);
    final devW = max(1, (w * 20).round());
    final devH = max(1, (h * 20).round());
    final px = calloc<Double>();
    final py = calloc<Double>();
    try {
      return [
        for (final r in rects)
          () {
            final xs = <double>[];
            final ys = <double>[];
            for (final (nx, ny) in [
              (r.left, r.top),
              (r.right, r.top),
              (r.left, r.bottom),
              (r.right, r.bottom),
            ]) {
              _p.deviceToPage(
                page,
                0,
                0,
                devW,
                devH,
                0,
                (nx * devW).round(),
                (ny * devH).round(),
                px,
                py,
              );
              xs.add(px.value);
              ys.add(py.value);
            }
            return PdfBox(
              xs.reduce(min),
              ys.reduce(min),
              xs.reduce(max),
              ys.reduce(max),
            ).inflate(margin);
          }(),
      ];
    } finally {
      calloc.free(px);
      calloc.free(py);
    }
  }

  Handle _loadFlattened(Handle doc, int index) {
    var page = _p.loadPage(doc, index);
    if (page == nullptr) throw const _PageFallback('Sayfa açılamadı.');
    final flat = _p.flattenPage(page, 0);
    if (flat == 0) {
      _p.closePage(page);
      throw const _PageFallback('Form alanları düzleştirilemedi.');
    }
    if (flat == 1) {
      _p.closePage(page);
      page = _p.loadPage(doc, index);
    }
    return page;
  }

  String _cleanSourcePage(
    Handle doc,
    int index,
    List<NormRect> rects,
    double margin,
  ) {
    final page = _loadFlattened(doc, index);
    try {
      while (_p.getAnnotCount(page) > 0) {
        if (_p.removeAnnot(page, 0) == 0) {
          throw const _PageFallback('Yorum kaldırılamadı.');
        }
      }

      final boxes = _toPdfBoxes(page, rects, margin);
      final chars = _collectChars(page);

      final expectedKept = StringBuffer();
      for (final entry in chars.entries) {
        if (_isInvisibleText(entry.key)) {
          continue;
        }
        for (final c in entry.value) {
          if (!boxes.any((b) => b.intersects(c.box))) {
            expectedKept.writeCharCode(c.code);
          }
        }
      }

      _processContainer(page, page, null, boxes, chars, _Affine.identity, 0);

      for (final b in boxes) {
        final rect = _p.createRect(b.left, b.bottom, b.width, b.height);
        _p.objSetFillColor(rect, 0, 0, 0, 255);
        _p.pathSetDrawMode(rect, 1, 0);
        _p.insertObject(page, rect);
      }

      if (_p.generateContent(page) == 0) {
        throw const _PageFallback('Sayfa içeriği yeniden yazılamadı.');
      }

      _verifyCleanPage(page, boxes, expectedKept.toString());
      return expectedKept.toString();
    } finally {
      _p.closePage(page);
    }
  }

  Map<int, String> _verifySaved(
    Uint8List pdf,
    VectorRedactionRequest req,
    Map<int, String> fallbacks,
    Map<int, String> expected,
  ) {
    final failed = <int, String>{};
    final out = _NativeDoc.open(_p, pdf, null);
    try {
      if (_p.getPageCount(out.handle) != req.pageOrder.length) {
        throw const VectorRedactionException(
          'Kaydedilen dosyanın sayfa sayısı yanlış.',
        );
      }
      for (var k = 0; k < req.pageOrder.length; k++) {
        final s = req.pageOrder[k];
        if (fallbacks.containsKey(s)) continue;
        final page = _p.loadPage(out.handle, k);
        try {
          final boxes = _toPdfBoxes(
            page,
            req.rectsBySourcePage[s] ?? const [],
            req.marginPt,
          );
          _verifyCleanPage(page, boxes, expected[s] ?? '');
          _verifyImagesInBoxes(page, null, boxes, _Affine.identity, 0);
        } on _PageFallback {
          failed[s] = 'Kaydedilen dosyada sayfa doğrulanamadı.';
        } finally {
          _p.closePage(page);
        }
      }
    } finally {
      out.close();
    }
    return failed;
  }

  void _verifyImagesInBoxes(
    Handle page,
    Handle? form,
    List<PdfBox> boxes,
    _Affine parent,
    int depth,
  ) {
    if (boxes.isEmpty) return;
    if (depth > 8) {
      throw const _PageFallback('İç içe nesne derinliği çok fazla.');
    }
    final count = form == null
        ? _p.countObjects(page)
        : _p.formCountObjects(form);
    for (var i = 0; i < count; i++) {
      final obj = form == null
          ? _p.getObject(page, i)
          : _p.formGetObject(form, i);
      if (obj == nullptr) continue;
      final type = _p.objType(obj);
      if (type != PdfObjType.image && type != PdfObjType.form) continue;
      final bounds = _bounds(obj);
      if (bounds == null || !boxes.any((b) => b.intersects(bounds))) continue;
      final m = form == null ? _matrixOf(obj) : _matrixOf(obj).then(parent);
      if (type == PdfObjType.form) {
        _verifyImagesInBoxes(page, obj, boxes, m, depth + 1);
      } else if (!_imageBlackInBoxes(obj, m, boxes)) {
        throw const _PageFallback(
          'Seçilen alandaki resim pikselleri siyah değil.',
        );
      }
    }
  }

  bool _imageBlackInBoxes(Handle image, _Affine m, List<PdfBox> boxes) {
    final bmp = _p.imageGetBitmap(image);
    if (bmp == nullptr) return false;
    try {
      final w = _p.bitmapWidth(bmp);
      final h = _p.bitmapHeight(bmp);
      final stride = _p.bitmapStride(bmp);
      final bpp = switch (_p.bitmapFormat(bmp)) {
        BitmapFormat.gray => 1,
        BitmapFormat.bgr => 3,
        BitmapFormat.bgrx || BitmapFormat.bgra => 4,
        _ => 0,
      };
      if (bpp == 0) return false;
      final inv = m.inverse();
      if (inv == null) return false;
      final buf = _p.bitmapBuffer(bmp).asTypedList(stride * h);
      for (final box in boxes) {
        final pts = [
          inv.apply(box.left, box.bottom),
          inv.apply(box.right, box.bottom),
          inv.apply(box.left, box.top),
          inv.apply(box.right, box.top),
        ];
        final us = pts.map((p) => p.$1);
        final vs = pts.map((p) => p.$2);
        final x0 = (us.reduce(min) * w).ceil().clamp(0, w);
        final x1 = (us.reduce(max) * w).floor().clamp(0, w);
        final y0 = ((1 - vs.reduce(max)) * h).ceil().clamp(0, h);
        final y1 = ((1 - vs.reduce(min)) * h).floor().clamp(0, h);
        for (var y = y0; y < y1; y++) {
          final row = y * stride;
          for (var x = x0; x < x1; x++) {
            final o = row + x * bpp;
            for (var k = 0; k < min(bpp, 3); k++) {
              if (buf[o + k] > 8) return false;
            }
          }
        }
      }
      return true;
    } finally {
      _p.bitmapDestroy(bmp);
    }
  }

  static List<String> checkRedactedAreas({
    required Uint8List pdf,
    required List<List<NormRect>> rectsByOutputPage,
    required Set<int> rasterizedOutputPages,
    double marginPt = 2.0,
    String? modulePath,
  }) {
    final p = PdfiumNative.load(modulePath: modulePath);
    final r = VectorRedactor._(p);
    final problems = <String>[];
    final out = _NativeDoc.open(p, pdf, null);
    try {
      if (p.getPageCount(out.handle) != rectsByOutputPage.length) {
        return ['Sayfa sayısı beklenenle eşleşmiyor.'];
      }
      for (var k = 0; k < rectsByOutputPage.length; k++) {
        final rects = rectsByOutputPage[k];
        if (rects.isEmpty) continue;
        final page = p.loadPage(out.handle, k);
        try {
          final boxes = r._toPdfBoxes(page, rects, marginPt);
          if (r._textInBoxes(page, boxes)) {
            problems.add('Sayfa ${k + 1}: seçilen alanda metin kaldı.');
          }
          if (!rasterizedOutputPages.contains(k)) {
            try {
              r._verifyImagesInBoxes(page, null, boxes, _Affine.identity, 0);
            } on _PageFallback catch (f) {
              problems.add('Sayfa ${k + 1}: ${f.reason}');
            }
          }
        } finally {
          p.closePage(page);
        }
      }
    } finally {
      out.close();
    }
    return problems;
  }

  static List<String> compareKeptText({
    required Uint8List source,
    required Uint8List output,
    required List<int> pageOrder,
    required Map<int, List<NormRect>> rectsBySourcePage,
    double marginPt = 2.0,
    double tolerancePt = 2.0,
    Set<int> skipOutputPages = const {},
    String? password,
    String? modulePath,
  }) {
    final p = PdfiumNative.load(modulePath: modulePath);
    final r = VectorRedactor._(p);
    final problems = <String>[];
    final src = _NativeDoc.open(p, source, password);
    final out = _NativeDoc.open(p, output, null);
    try {
      if (p.getPageCount(out.handle) != pageOrder.length) {
        return ['Sayfa sayısı beklenenle eşleşmiyor.'];
      }
      for (var k = 0; k < pageOrder.length; k++) {
        if (skipOutputPages.contains(k)) continue;
        final s = pageOrder[k];
        final srcPage = p.loadPage(src.handle, s);
        final outPage = p.loadPage(out.handle, k);
        try {
          final boxes = r._toPdfBoxes(
            srcPage,
            rectsBySourcePage[s] ?? const [],
            marginPt + tolerancePt,
          );
          final expected = <int, int>{};
          for (final e in r._collectChars(srcPage).entries) {
            if (r._isInvisibleText(e.key)) continue;
            for (final c in e.value) {
              if (boxes.any((b) => b.intersects(c.box))) continue;
              if (String.fromCharCode(c.code).trim().isEmpty) continue;
              expected[c.code] = (expected[c.code] ?? 0) + 1;
            }
          }
          final actual = <int, int>{};
          for (final list in r._collectChars(outPage).values) {
            for (final c in list) {
              actual[c.code] = (actual[c.code] ?? 0) + 1;
            }
          }
          var missing = 0;
          expected.forEach((code, n) {
            final have = actual[code] ?? 0;
            if (have < n) missing += n - have;
          });
          if (missing > 0) {
            problems.add(
              'Sayfa ${k + 1}: seçim dışındaki $missing karakter kayboldu veya bozuldu.',
            );
          }
        } finally {
          p.closePage(srcPage);
          p.closePage(outPage);
        }
      }
    } finally {
      out.close();
      src.close();
    }
    return problems;
  }

  bool _textInBoxes(Handle page, List<PdfBox> boxes) {
    final shrunk = [for (final b in boxes) b.inflate(-0.25)];
    final tp = _p.textLoadPage(page);
    if (tp == nullptr) return false;
    final rect = calloc<FsRectF>();
    try {
      final n = _p.textCountChars(tp);
      for (var i = 0; i < n; i++) {
        if (_p.textGetTextObject(tp, i) == nullptr) continue;
        if (_p.textGetLooseCharBox(tp, i, rect) == 0) continue;
        final box = PdfBox(
          min(rect.ref.left, rect.ref.right),
          min(rect.ref.bottom, rect.ref.top),
          max(rect.ref.left, rect.ref.right),
          max(rect.ref.bottom, rect.ref.top),
        );
        if (shrunk.any((b) => b.intersects(box))) return true;
      }
      return false;
    } finally {
      calloc.free(rect);
      _p.textClosePage(tp);
    }
  }

  Map<Handle, List<_CharInfo>> _collectChars(Handle page) {
    final result = <Handle, List<_CharInfo>>{};
    final tp = _p.textLoadPage(page);
    if (tp == nullptr) return result;
    final rect = calloc<FsRectF>();
    final ox = calloc<Double>();
    final oy = calloc<Double>();
    try {
      final n = _p.textCountChars(tp);
      for (var i = 0; i < n; i++) {
        final obj = _p.textGetTextObject(tp, i);
        if (obj == nullptr) continue;
        if (_p.textGetLooseCharBox(tp, i, rect) == 0) continue;
        _p.textGetCharOrigin(tp, i, ox, oy);
        final box = PdfBox(
          min(rect.ref.left, rect.ref.right),
          min(rect.ref.bottom, rect.ref.top),
          max(rect.ref.left, rect.ref.right),
          max(rect.ref.bottom, rect.ref.top),
        );
        (result[obj] ??= []).add(
          _CharInfo(_p.textGetUnicode(tp, i), box, ox.value, oy.value),
        );
      }
    } finally {
      calloc.free(rect);
      calloc.free(ox);
      calloc.free(oy);
      _p.textClosePage(tp);
    }
    return result;
  }

  bool _isInvisibleText(Handle obj) =>
      _p.objType(obj) == PdfObjType.text &&
      _invisibleRenderModes.contains(_p.textGetRenderMode(obj));

  PdfBox? _bounds(Handle obj) {
    final l = calloc<Float>();
    final b = calloc<Float>();
    final r = calloc<Float>();
    final t = calloc<Float>();
    try {
      if (_p.objBounds(obj, l, b, r, t) == 0) return null;
      return PdfBox(l.value, b.value, r.value, t.value);
    } finally {
      calloc.free(l);
      calloc.free(b);
      calloc.free(r);
      calloc.free(t);
    }
  }

  void _processContainer(
    Handle page,
    Handle container,
    Handle? form,
    List<PdfBox> boxes,
    Map<Handle, List<_CharInfo>> chars,
    _Affine parent,
    int depth,
  ) {
    if (depth > 8) {
      throw const _PageFallback('İç içe nesne derinliği çok fazla.');
    }
    final count = form == null
        ? _p.countObjects(container)
        : _p.formCountObjects(form);
    final toRemove = <Handle>[];
    final toInsert = <Handle>[];

    for (var i = 0; i < count; i++) {
      final obj = form == null
          ? _p.getObject(container, i)
          : _p.formGetObject(form, i);
      if (obj == nullptr) {
        continue;
      }
      final type = _p.objType(obj);

      if (type == PdfObjType.text && _isInvisibleText(obj)) {
        toRemove.add(obj);
        continue;
      }

      final bounds = _bounds(obj);
      if (bounds == null) {
        throw const _PageFallback('Nesne sınırları okunamadı.');
      }
      if (!boxes.any((b) => b.intersects(bounds))) {
        continue;
      }
      final fullyInside = boxes.any((b) => b.containsBox(bounds));

      switch (type) {
        case PdfObjType.text:
          final objChars = chars[obj] ?? const <_CharInfo>[];
          if (objChars.isEmpty) {
            if (fullyInside) {
              toRemove.add(obj);
              break;
            }
            throw const _PageFallback(
              'Okunamayan metin seçim alanıyla kesişiyor.',
            );
          }
          final hit = objChars
              .where((c) => boxes.any((b) => b.intersects(c.box)))
              .toList();
          if (hit.isEmpty) break;
          toRemove.add(obj);
          if (hit.length == objChars.length) break;
          final objMatrix = _matrixOf(obj);
          final m = form == null ? objMatrix : objMatrix.then(parent);
          for (final c in objChars) {
            if (hit.contains(c)) continue;
            toInsert.add(_recreateChar(obj, c, m));
          }
        case PdfObjType.image:
          if (fullyInside) {
            toRemove.add(obj);
          } else {
            final m = form == null
                ? _matrixOf(obj)
                : _matrixOf(obj).then(parent);
            _blackOutImage(page, obj, m, boxes);
          }
        case PdfObjType.path:
          if (fullyInside) {
            toRemove.add(obj);
          } else if (_p.pathCountSegments(obj) > _maxSimplePathSegments) {
            throw const _PageFallback(
              'Karmaşık çizim seçim alanıyla kesişiyor.',
            );
          }
        case PdfObjType.form:
          if (fullyInside) {
            toRemove.add(obj);
          } else {
            final m = form == null
                ? _matrixOf(obj)
                : _matrixOf(obj).then(parent);
            _processContainer(page, container, obj, boxes, chars, m, depth + 1);
          }
        default:
          if (fullyInside) {
            toRemove.add(obj);
          } else {
            throw const _PageFallback(
              'Desteklenmeyen nesne seçim alanıyla kesişiyor.',
            );
          }
      }
    }

    for (final obj in toRemove) {
      final ok = form == null
          ? _p.removeObject(container, obj)
          : _p.formRemoveObject(form, obj);
      if (ok == 0) throw const _PageFallback('Nesne kaldırılamadı.');
      _p.destroyObject(obj);
    }
    for (final obj in toInsert) {
      _p.insertObject(page, obj);
    }
  }

  _Affine _matrixOf(Handle obj) {
    final m = calloc<FsMatrix>();
    try {
      if (_p.objGetMatrix(obj, m) == 0) {
        throw const _PageFallback('Nesne konumu okunamadı.');
      }
      return _Affine(m.ref.a, m.ref.b, m.ref.c, m.ref.d, m.ref.e, m.ref.f);
    } finally {
      calloc.free(m);
    }
  }

  Handle _recreateChar(Handle original, _CharInfo c, _Affine matrix) {
    final doc = _docOfText(original);
    final font = _p.textGetFont(original);
    final sizePtr = calloc<Float>();
    final r = calloc<UnsignedInt>();
    final g = calloc<UnsignedInt>();
    final b = calloc<UnsignedInt>();
    final a = calloc<UnsignedInt>();
    final m = calloc<FsMatrix>();
    final units = String.fromCharCode(c.code).codeUnits;
    final text = calloc<Uint16>(units.length + 1);
    try {
      if (font == nullptr || _p.textGetFontSize(original, sizePtr) == 0) {
        throw const _PageFallback('Yazı tipi bilgisi okunamadı.');
      }
      final obj = _p.createTextObj(doc, font, sizePtr.value);
      if (obj == nullptr) {
        throw const _PageFallback('Metin yeniden oluşturulamadı.');
      }
      for (var i = 0; i < units.length; i++) {
        text[i] = units[i];
      }
      text[units.length] = 0;
      if (_p.textSetText(obj, text) == 0) {
        _p.destroyObject(obj);
        throw const _PageFallback('Metin yeniden yazılamadı.');
      }
      if (_p.objGetFillColor(original, r, g, b, a) != 0) {
        _p.objSetFillColor(obj, r.value, g.value, b.value, a.value);
      }
      if (_p.objGetStrokeColor(original, r, g, b, a) != 0) {
        _p.objSetStrokeColor(obj, r.value, g.value, b.value, a.value);
      }
      _p.textSetRenderMode(obj, _p.textGetRenderMode(original));
      m.ref
        ..a = matrix.a
        ..b = matrix.b
        ..c = matrix.c
        ..d = matrix.d
        ..e = c.originX
        ..f = c.originY;
      _p.objSetMatrix(obj, m);
      return obj;
    } finally {
      calloc.free(sizePtr);
      calloc.free(r);
      calloc.free(g);
      calloc.free(b);
      calloc.free(a);
      calloc.free(m);
      calloc.free(text);
    }
  }

  Handle? _currentDoc;
  Handle _docOfText(Handle _) {
    final d = _currentDoc;
    if (d == null) throw const _PageFallback('Belge bağlamı yok.');
    return d;
  }

  void _blackOutImage(
    Handle page,
    Handle image,
    _Affine m,
    List<PdfBox> boxes,
  ) {
    final bmp = _p.imageGetBitmap(image);
    if (bmp == nullptr) throw const _PageFallback('Resim okunamadı.');
    try {
      final w = _p.bitmapWidth(bmp);
      final h = _p.bitmapHeight(bmp);
      final stride = _p.bitmapStride(bmp);
      final format = _p.bitmapFormat(bmp);
      final bpp = switch (format) {
        BitmapFormat.gray => 1,
        BitmapFormat.bgr => 3,
        BitmapFormat.bgrx || BitmapFormat.bgra => 4,
        _ => throw const _PageFallback('Resim biçimi desteklenmiyor.'),
      };
      final inv = m.inverse();
      if (inv == null) throw const _PageFallback('Resim konumu çözülemedi.');
      final buf = _p.bitmapBuffer(bmp).asTypedList(stride * h);
      var changed = false;
      for (final box in boxes) {
        final pts = [
          inv.apply(box.left, box.bottom),
          inv.apply(box.right, box.bottom),
          inv.apply(box.left, box.top),
          inv.apply(box.right, box.top),
        ];
        final us = pts.map((p) => p.$1);
        final vs = pts.map((p) => p.$2);
        final x0 = (us.reduce(min) * w).floor() - 1;
        final x1 = (us.reduce(max) * w).ceil() + 1;
        final y0 = ((1 - vs.reduce(max)) * h).floor() - 1;
        final y1 = ((1 - vs.reduce(min)) * h).ceil() + 1;
        final cx0 = x0.clamp(0, w);
        final cx1 = x1.clamp(0, w);
        final cy0 = y0.clamp(0, h);
        final cy1 = y1.clamp(0, h);
        if (cx0 >= cx1 || cy0 >= cy1) continue;
        changed = true;
        for (var y = cy0; y < cy1; y++) {
          final row = y * stride;
          for (var x = cx0; x < cx1; x++) {
            final o = row + x * bpp;
            for (var k = 0; k < bpp; k++) {
              buf[o + k] = 0;
            }
            if (format == BitmapFormat.bgra) buf[o + 3] = 255;
          }
        }
      }
      if (!changed) return;
      final pages = calloc<Handle>()..value = page;
      final ok = _p.imageSetBitmap(pages, 1, image, bmp);
      calloc.free(pages);
      if (ok == 0) throw const _PageFallback('Resim güncellenemedi.');
    } finally {
      _p.bitmapDestroy(bmp);
    }
  }

  void _verifyCleanPage(Handle page, List<PdfBox> boxes, String expectedKept) {
    final shrunk = [for (final b in boxes) b.inflate(-0.25)];
    final tp = _p.textLoadPage(page);
    if (tp == nullptr) throw const _PageFallback('Sayfa metni doğrulanamadı.');
    final rect = calloc<FsRectF>();
    final kept = StringBuffer();
    try {
      final n = _p.textCountChars(tp);
      for (var i = 0; i < n; i++) {
        final obj = _p.textGetTextObject(tp, i);
        if (obj == nullptr) continue;
        if (_p.textGetLooseCharBox(tp, i, rect) == 0) continue;
        final box = PdfBox(
          min(rect.ref.left, rect.ref.right),
          min(rect.ref.bottom, rect.ref.top),
          max(rect.ref.left, rect.ref.right),
          max(rect.ref.bottom, rect.ref.top),
        );
        if (shrunk.any((b) => b.intersects(box))) {
          throw const _PageFallback('Seçilen alanda metin kaldı.');
        }
        kept.writeCharCode(_p.textGetUnicode(tp, i));
      }
    } finally {
      calloc.free(rect);
      _p.textClosePage(tp);
    }
    List<int> sortedRunes(String s) =>
        s.replaceAll(RegExp(r'\s'), '').runes.toList()..sort();
    final expected = sortedRunes(expectedKept);
    final actual = sortedRunes(kept.toString());
    var same = expected.length == actual.length;
    for (var i = 0; same && i < expected.length; i++) {
      same = expected[i] == actual[i];
    }
    if (!same) {
      throw const _PageFallback('Kalan metin doğru yeniden yazılamadı.');
    }
  }

  void _insertRasterPage(
    Handle freshDoc,
    int sourceIndex,
    Handle dest,
    int destIndex,
    List<NormRect> rects,
    double dpi,
    double marginPt,
  ) {
    final page = _p.loadPage(freshDoc, sourceIndex);
    if (page == nullptr) {
      throw const VectorRedactionException('Sayfa açılamadı.');
    }
    try {
      _p.flattenPage(page, 0);
    } catch (_) {}
    _p.closePage(page);
    final flat = _p.loadPage(freshDoc, sourceIndex);
    final wPt = _p.pageWidth(flat);
    final hPt = _p.pageHeight(flat);
    final w = max(1, (wPt * dpi / 72).round());
    final h = max(1, (hPt * dpi / 72).round());
    final bmp = _p.bitmapCreateEx(w, h, BitmapFormat.bgr, nullptr, 0);
    if (bmp == nullptr) {
      _p.closePage(flat);
      throw const VectorRedactionException(
        'Sayfa görüntüsü için bellek ayrılamadı.',
      );
    }
    try {
      _p.bitmapFillRect(bmp, 0, 0, w, h, 0xFFFFFFFF);
      _p.renderPageBitmap(bmp, flat, 0, 0, w, h, 0, 0x01);
      final marginPx = (marginPt * dpi / 72).ceil();
      for (final r in rects) {
        final x0 = ((r.left * w).floor() - marginPx).clamp(0, w);
        final y0 = ((r.top * h).floor() - marginPx).clamp(0, h);
        final x1 = ((r.right * w).ceil() + marginPx).clamp(0, w);
        final y1 = ((r.bottom * h).ceil() + marginPx).clamp(0, h);
        if (x1 > x0 && y1 > y0) {
          _p.bitmapFillRect(bmp, x0, y0, x1 - x0, y1 - y0, 0xFF000000);
        }
      }
      final newPage = _p.newPage(dest, destIndex, wPt, hPt);
      final img = _p.newImageObj(dest);
      final pages = calloc<Handle>()..value = newPage;
      final ok = _p.imageSetBitmap(pages, 1, img, bmp);
      calloc.free(pages);
      if (ok == 0) {
        throw const VectorRedactionException('Sayfa görüntüsü yazılamadı.');
      }
      final m = calloc<FsMatrix>();
      m.ref
        ..a = wPt
        ..b = 0
        ..c = 0
        ..d = hPt
        ..e = 0
        ..f = 0;
      _p.objSetMatrix(img, m);
      calloc.free(m);
      _p.insertObject(newPage, img);
      if (_p.generateContent(newPage) == 0) {
        throw const VectorRedactionException('Sayfa görüntüsü yazılamadı.');
      }
      _p.closePage(newPage);
    } finally {
      _p.bitmapDestroy(bmp);
      _p.closePage(flat);
    }
  }

  static BytesBuilder? _sink;

  static int _writeBlock(
    Pointer<FpdfFileWrite> self,
    Pointer<Void> data,
    int size,
  ) {
    _sink!.add(Uint8List.fromList(data.cast<Uint8>().asTypedList(size)));
    return 1;
  }

  Uint8List _save(Handle doc) {
    final fw = calloc<FpdfFileWrite>();
    fw.ref
      ..version = 1
      ..writeBlock = Pointer.fromFunction<WriteBlockNative>(_writeBlock, 0);
    _sink = BytesBuilder(copy: false);
    try {
      if (_p.saveAsCopy(doc, fw, 2) == 0) {
        throw const VectorRedactionException('Yeni PDF kaydedilemedi.');
      }
      return _sink!.takeBytes();
    } finally {
      _sink = null;
      calloc.free(fw);
    }
  }
}

class _RunOutput {
  final Uint8List pdf;
  final Map<int, String> rasterizedPages;
  final Map<int, String> expected;
  const _RunOutput(this.pdf, this.rasterizedPages, this.expected);
}

class _NativeDoc {
  _NativeDoc(this._p, this.handle, this._buffer, this._password);
  final PdfiumNative _p;
  final Handle handle;
  final Pointer<Uint8> _buffer;
  final Pointer<Utf8>? _password;

  static _NativeDoc open(PdfiumNative p, Uint8List bytes, String? password) {
    final buf = malloc<Uint8>(bytes.length);
    buf.asTypedList(bytes.length).setAll(0, bytes);
    final pw = password?.toNativeUtf8();
    final doc = p.loadMemDocument64(
      buf.cast(),
      bytes.length,
      (pw ?? nullptr).cast(),
    );
    if (doc == nullptr) {
      malloc.free(buf);
      if (pw != null) malloc.free(pw);
      throw VectorRedactionException(
        p.getLastError() == 4
            ? 'PDF şifresi gerekli veya yanlış.'
            : 'PDF açılamadı.',
      );
    }
    return _NativeDoc(p, doc, buf, pw);
  }

  void close() {
    _p.closeDocument(handle);
    malloc.free(_buffer);
    if (_password != null) malloc.free(_password);
  }
}

class _Affine {
  final double a, b, c, d, e, f;
  const _Affine(this.a, this.b, this.c, this.d, this.e, this.f);
  static const identity = _Affine(1, 0, 0, 1, 0, 0);

  (double, double) apply(double x, double y) =>
      (a * x + c * y + e, b * x + d * y + f);

  _Affine then(_Affine o) => _Affine(
    a * o.a + b * o.c,
    a * o.b + b * o.d,
    c * o.a + d * o.c,
    c * o.b + d * o.d,
    e * o.a + f * o.c + o.e,
    e * o.b + f * o.d + o.f,
  );

  _Affine? inverse() {
    final det = a * d - b * c;
    if (det.abs() < 1e-12) return null;
    return _Affine(
      d / det,
      -b / det,
      -c / det,
      a / det,
      (c * f - d * e) / det,
      (b * e - a * f) / det,
    );
  }
}
