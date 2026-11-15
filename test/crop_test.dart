import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/core/utils/crop_geometry.dart';
import 'package:pure_scan/features/document_editor/presentation/screens/crop_page_screen.dart';
import 'package:pure_scan/shared/models/scanned_page.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';

void main() {
  group('CropGeometry', () {
    const frame = Rect.fromLTWH(0, 0, 300, 400);

    test('çerçeve başta tüm fotoğrafı kaplar', () {
      expect(CropGeometry.isFull(CropGeometry.full), isTrue);
    });

    test('köşe, kenar ve iç kısım doğru tutamaca denk gelir', () {
      expect(
        CropGeometry.hitTest(frame, const Offset(5, 5), 30),
        CropHandle.topLeft,
      );
      expect(
        CropGeometry.hitTest(frame, const Offset(298, 395), 30),
        CropHandle.bottomRight,
      );
      expect(
        CropGeometry.hitTest(frame, const Offset(150, 3), 30),
        CropHandle.top,
      );
      expect(
        CropGeometry.hitTest(frame, const Offset(-10, 200), 30),
        CropHandle.left,
      );
      expect(
        CropGeometry.hitTest(frame, const Offset(150, 200), 30),
        CropHandle.move,
      );
      expect(CropGeometry.hitTest(frame, const Offset(500, 500), 30), isNull);
    });

    test('köşeden içeri çekmek iki kenarı birden küçültür', () {
      final r = CropGeometry.drag(
        CropGeometry.full,
        CropHandle.bottomRight,
        const Offset(-0.3, -0.2),
      );
      expect(r.right, closeTo(0.7, 1e-9));
      expect(r.bottom, closeTo(0.8, 1e-9));
      expect(r.left, 0);
      expect(r.top, 0);
    });

    test('kenar tutamacı yalnızca kendi kenarını oynatır', () {
      final r = CropGeometry.drag(
        CropGeometry.full,
        CropHandle.left,
        const Offset(0.25, 0.4),
      );
      expect(r, const Rect.fromLTRB(0.25, 0, 1, 1));
    });

    test(
      'çerçeve fotoğrafın dışına çıkamaz ve en küçük boyutun altına inemez',
      () {
        final out = CropGeometry.drag(
          CropGeometry.full,
          CropHandle.topLeft,
          const Offset(-0.5, -0.5),
        );
        expect(out, CropGeometry.full);
        final tiny = CropGeometry.drag(
          CropGeometry.full,
          CropHandle.right,
          const Offset(-2, 0),
        );
        expect(tiny.width, closeTo(0.1, 1e-9));
      },
    );

    test('taşıma çerçeveyi fotoğrafın içinde tutar', () {
      const start = Rect.fromLTRB(0.2, 0.2, 0.6, 0.6);
      final r = CropGeometry.drag(
        start,
        CropHandle.move,
        const Offset(0.9, -0.9),
      );
      expect(r.left, closeTo(0.6, 1e-9));
      expect(r.top, closeTo(0, 1e-9));
      expect(r.right, closeTo(1, 1e-9));
      expect(r.bottom, closeTo(0.4, 1e-9));
    });
  });

  testWidgets('sağ alt köşe içeri çekilip kırpılınca sayfa küçülür', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    late Directory dir;
    late String path;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('purescan_crop_');
      path = '${dir.path}/page.png';
      final image = img.Image(width: 600, height: 800, numChannels: 3);
      img.fill(image, color: img.ColorRgb8(255, 255, 255));
      await File(path).writeAsBytes(img.encodePng(image));
    });
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });

    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => dir.path,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        pathProvider,
        null,
      ),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentSessionProvider.notifier).setPages([
      ScannedPage(
        id: 'p1',
        originalImagePath: path,
        currentImagePath: path,
        width: 600,
        height: 800,
        pageIndex: 0,
      ),
    ]);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SizedBox()),
        GoRoute(
          path: '/crop',
          builder: (_, _) => const CropPageScreen(pageId: 'p1'),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    router.push('/crop');
    await tester.pumpAndSettle();

    final imageBox = tester.getRect(find.byType(Image));
    await tester.dragFrom(
      imageBox.bottomRight - const Offset(2, 2),
      Offset(-imageBox.width / 2, -imageBox.height / 2),
    );
    await tester.pump();

    await tester.runAsync(() async {
      await tester.tap(find.text('Kırp'));
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    });
    await tester.pumpAndSettle();

    expect(find.byType(CropPageScreen), findsNothing);
    final page = container.read(documentSessionProvider).pages.single;
    expect(page.isCropped, isTrue);
    expect(page.width, closeTo(300, 6));
    expect(page.height, closeTo(400, 8));
  });
}
