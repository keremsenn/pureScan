import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;

class EnhancePreview {
  final Uint8List before;
  final Uint8List after;
  final bool tooBlurry;

  const EnhancePreview(this.before, this.after, this.tooBlurry);
}

class ImageProcessingService {
  ImageProcessingService._();

  static const double _amount = 1.4;
  static const double _noiseFloor = 4;
  static const int _previewWidth = 1600;
  static const int _measureWidth = 900;
  static const int _minEdgePixels = 200;
  static const double _blankPageSpread = 5;
  static const double tooBlurryBelow = 0.42;

  static img.Image sharpen(img.Image source) {
    final rgb = source.convert(format: img.Format.uint8, numChannels: 3);
    final w = rgb.width;
    final h = rgb.height;
    final input = rgb.getBytes(order: img.ChannelOrder.rgb);
    final luma = _luma(input, w, h);
    final blurred = _blur(luma, w, h, max(1, (max(w, h) / 1300).round()));
    final output = Uint8List(w * h * 3);

    for (var p = 0; p < w * h; p++) {
      final diff = luma[p] - blurred[p];
      final size = diff.abs() - _noiseFloor;
      final delta = size <= 0 ? 0.0 : diff.sign * size * _amount;
      for (var c = 0; c < 3; c++) {
        final k = p * 3 + c;
        output[k] = (input[k] + delta).round().clamp(0, 255);
      }
    }
    return img.Image.fromBytes(
      width: w,
      height: h,
      bytes: output.buffer,
      numChannels: 3,
      order: img.ChannelOrder.rgb,
    );
  }

  static double? edgeSharpness(img.Image source) {
    final small = source.width > _measureWidth
        ? img.copyResize(
            source,
            width: _measureWidth,
            interpolation: img.Interpolation.average,
          )
        : source;
    final rgb = small.convert(format: img.Format.uint8, numChannels: 3);
    final w = rgb.width;
    final h = rgb.height;
    if (w < 3 || h < 3) return null;
    final y = _luma(rgb.getBytes(order: img.ChannelOrder.rgb), w, h);

    var gradient = 0.0;
    var curvature = 0.0;
    var count = 0;
    for (var row = 1; row < h - 1; row++) {
      for (var col = 1; col < w - 1; col++) {
        final i = row * w + col;
        final dx = (y[i + 1] - y[i - 1]) / 2;
        final dy = (y[i + w] - y[i - w]) / 2;
        final g = dx.abs() + dy.abs();
        if (g < 20) continue;
        gradient += g;
        curvature += (y[i - 1] + y[i + 1] + y[i - w] + y[i + w] - 4 * y[i])
            .abs();
        count++;
      }
    }
    if (count < _minEdgePixels) {
      final mean = y.reduce((a, b) => a + b) / y.length;
      var spread = 0.0;
      for (final v in y) {
        spread += (v - mean) * (v - mean);
      }
      return sqrt(spread / y.length) > _blankPageSpread ? 0 : null;
    }
    return curvature / gradient;
  }

  static Future<img.Image> sharpenFile(String path) {
    return Isolate.run(() {
      final decoded = img.decodePng(File(path).readAsBytesSync());
      if (decoded == null) throw Exception('Sayfa görüntüsü okunamadı.');
      return sharpen(decoded);
    });
  }

  static Future<EnhancePreview> previewFile(String path) {
    return Isolate.run(() {
      final decoded = img.decodePng(File(path).readAsBytesSync());
      if (decoded == null) throw Exception('Sayfa görüntüsü okunamadı.');
      final score = edgeSharpness(decoded);
      final small = decoded.width > _previewWidth
          ? img.copyResize(
              decoded,
              width: _previewWidth,
              interpolation: img.Interpolation.average,
            )
          : decoded;
      return EnhancePreview(
        img.encodeJpg(small, quality: 90),
        img.encodeJpg(sharpen(small), quality: 90),
        score != null && score < tooBlurryBelow,
      );
    });
  }

  static Float32List _luma(Uint8List rgb, int w, int h) {
    final out = Float32List(w * h);
    for (var p = 0; p < w * h; p++) {
      out[p] =
          0.299 * rgb[p * 3] + 0.587 * rgb[p * 3 + 1] + 0.114 * rgb[p * 3 + 2];
    }
    return out;
  }

  static Float32List _blur(Float32List src, int w, int h, int radius) {
    var a = src;
    for (var pass = 0; pass < 3; pass++) {
      a = _boxLine(a, w, h, radius, horizontal: true);
      a = _boxLine(a, w, h, radius, horizontal: false);
    }
    return a;
  }

  static Float32List _boxLine(
    Float32List src,
    int w,
    int h,
    int radius, {
    required bool horizontal,
  }) {
    final out = Float32List(src.length);
    final lines = horizontal ? h : w;
    final length = horizontal ? w : h;
    final step = horizontal ? 1 : w;
    final lineStep = horizontal ? w : 1;
    final window = 2 * radius + 1;
    for (var l = 0; l < lines; l++) {
      final base = l * lineStep;
      double at(int i) => src[base + i.clamp(0, length - 1) * step];
      var sum = 0.0;
      for (var i = -radius; i <= radius; i++) {
        sum += at(i);
      }
      for (var i = 0; i < length; i++) {
        out[base + i * step] = sum / window;
        sum += at(i + radius + 1) - at(i - radius);
      }
    }
    return out;
  }
}
