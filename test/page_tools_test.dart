import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pure_scan/shared/providers/document_session_provider.dart';
import 'package:pure_scan/shared/services/image_processing_service.dart';

img.Image textPage() {
  final page = img.Image(width: 1000, height: 1300);
  img.fill(page, color: img.ColorRgb8(245, 245, 240));
  for (var line = 0; line < 28; line++) {
    img.drawString(
      page,
      'Belge satiri $line: 4821 numarali kayit ve aciklama metni',
      font: img.arial24,
      x: 40,
      y: 40 + line * 44,
      color: img.ColorRgb8(25, 25, 25),
    );
  }
  return page;
}

double meanError(img.Image a, img.Image b) {
  var total = 0.0;
  for (var y = 0; y < a.height; y += 2) {
    for (var x = 0; x < a.width; x += 2) {
      total += (a.getPixel(x, y).r - b.getPixel(x, y).r).abs();
    }
  }
  return total / ((a.height / 2).ceil() * (a.width / 2).ceil());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bulanık yazı keskin haline yaklaşır', () {
    final sharp = textPage();
    final blurred = img.gaussianBlur(img.Image.from(sharp), radius: 2);
    final out = ImageProcessingService.sharpen(blurred);

    expect(meanError(out, sharp), lessThan(meanError(blurred, sharp)));
    expect(
      ImageProcessingService.edgeSharpness(out)!,
      greaterThan(ImageProcessingService.edgeSharpness(blurred)!),
    );
  });

  test('düz kağıt ve renkler bozulmaz, kaynak değişmez', () {
    final flat = img.Image(width: 200, height: 200);
    img.fill(flat, color: img.ColorRgb8(200, 150, 90));
    final out = ImageProcessingService.sharpen(flat);

    final p = out.getPixel(100, 100);
    expect([p.r, p.g, p.b], [200, 150, 90]);
    expect(flat.getPixel(100, 100).r, 200);
  });

  test('çok bulanık sayfa ayırt edilir, boş sayfa uyarılmaz', () {
    final sharp = textPage();
    final heavy = img.gaussianBlur(img.Image.from(sharp), radius: 6);
    final blank = img.Image(width: 900, height: 1200);
    img.fill(blank, color: img.ColorRgb8(250, 250, 250));

    expect(
      ImageProcessingService.edgeSharpness(sharp)!,
      greaterThan(ImageProcessingService.tooBlurryBelow),
    );
    expect(
      ImageProcessingService.edgeSharpness(heavy)!,
      lessThan(ImageProcessingService.tooBlurryBelow),
    );
    expect(ImageProcessingService.edgeSharpness(blank), isNull);
    final smeared = img.gaussianBlur(img.Image.from(sharp), radius: 20);
    expect(
      ImageProcessingService.edgeSharpness(smeared)!,
      lessThan(ImageProcessingService.tooBlurryBelow),
    );
  });

  test('netleştirme geri alınınca sayfa eski haline döner', () async {
    final temp = await Directory.systemTemp.createTemp('netlestirme_');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => temp.path);
    final container = ProviderContainer();
    addTearDown(() async {
      container.dispose();
      await temp.delete(recursive: true);
    });

    final notifier = container.read(documentSessionProvider.notifier);
    await notifier.initSession();
    final source = File(
      '${temp.path}/kaynak.png',
    )..writeAsBytesSync(img.encodePng(img.gaussianBlur(textPage(), radius: 2)));
    await notifier.addPageFromImage(source);
    final before = container.read(documentSessionProvider).pages.single;
    final beforeBytes = File(before.currentImagePath).readAsBytesSync();

    await notifier.enhancePage(before.id);
    final sharpened = container.read(documentSessionProvider).pages.single;
    expect(sharpened.isEnhanced, isTrue);
    expect(sharpened.currentImagePath, isNot(before.currentImagePath));

    await notifier.undoEnhance(before.id);
    final restored = container.read(documentSessionProvider).pages.single;
    expect(restored.isEnhanced, isFalse);
    expect(restored.preEnhancePath, isNull);
    expect(restored.currentImagePath, before.currentImagePath);
    expect(File(restored.currentImagePath).readAsBytesSync(), beforeBytes);
    expect(File(sharpened.currentImagePath).existsSync(), isFalse);
  });
}
