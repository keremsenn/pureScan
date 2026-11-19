import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pure_scan/shared/models/scanned_page.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';

ScannedPage pdfPage(int i) => ScannedPage(
  id: 'p$i',
  originalImagePath: 'x',
  currentImagePath: 'x',
  width: 100,
  height: 140,
  pageIndex: i,
  sourceDpi: 200,
  sourcePageIndex: i,
);

void main() {
  late ProviderContainer container;
  SessionState state() => container.read(documentSessionProvider);

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  test('değiştirilmemiş PDF sayfaları PDF olarak korunur', () {
    container.read(documentSessionProvider.notifier).setPages([
      pdfPage(0),
      pdfPage(1),
    ], sourcePdfPath: 'source.pdf');
    expect(state().canKeepAsPdf, isTrue);
    expect(state().keepAsPdfBlocker, isNull);
  });

  test('sıralama ve silme PDF olarak korumayı engellemez', () {
    final n = container.read(documentSessionProvider.notifier);
    n.setPages([
      pdfPage(0),
      pdfPage(1),
      pdfPage(2),
    ], sourcePdfPath: 'source.pdf');
    n.reorderPages(0, 3);
    expect(state().pages.map((p) => p.sourcePageIndex), [1, 2, 0]);
    expect(state().canKeepAsPdf, isTrue);
  });

  test('döndürülmüş veya kırpılmış sayfa belgeyi görüntüye çevirir', () {
    container.read(documentSessionProvider.notifier).setPages([
      pdfPage(0),
      pdfPage(1).copyWith(rotationDegrees: 90),
    ], sourcePdfPath: 'source.pdf');
    expect(state().canKeepAsPdf, isFalse);
    expect(state().keepAsPdfBlocker, contains('döndürüldüğü'));
  });

  test('fotoğraf eklenmiş belge görüntüye çevrilir', () {
    container.read(documentSessionProvider.notifier).setPages([
      pdfPage(0),
      const ScannedPage(
        id: 'foto',
        originalImagePath: 'x',
        currentImagePath: 'x',
        width: 100,
        height: 140,
        pageIndex: 1,
      ),
    ], sourcePdfPath: 'source.pdf');
    expect(state().canKeepAsPdf, isFalse);
    expect(state().keepAsPdfBlocker, contains('fotoğraf'));
  });

  test('kamera veya fotoğrafla başlayan belge zaten görüntüdür', () {
    container.read(documentSessionProvider.notifier).setPages([pdfPage(0)]);
    expect(state().canKeepAsPdf, isFalse);
    expect(state().keepAsPdfBlocker, isNull);
  });
}
