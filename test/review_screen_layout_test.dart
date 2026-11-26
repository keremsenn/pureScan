import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/features/redaction/presentation/screens/review_and_warning_screen.dart';
import 'package:pure_scan/shared/models/scanned_page.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';
import 'package:pure_scan/shared/providers/settings_provider.dart';

void main() {
  for (final (width, textScale) in [(320.0, 1.0), (360.0, 1.3), (411.0, 1.0)]) {
    testWidgets(
      'Son kontrol ekranı taşmıyor: genişlik $width, yazı ölçeği $textScale',
      (tester) async {
        tester.view.physicalSize = Size(width * 3, 2400);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        );
        addTearDown(container.dispose);
        container.read(documentSessionProvider.notifier).setPages([
          for (var i = 0; i < 12; i++)
            ScannedPage(
              id: 'p$i',
              originalImagePath: 'x',
              currentImagePath: 'x',
              width: 100,
              height: 140,
              pageIndex: i,
            ),
        ]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.theme,
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 800),
                  textScaler: TextScaler.linear(textScale),
                ),
                child: const ReviewAndWarningScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Toplam sayfa'), findsOneWidget);
      },
    );
  }
}
