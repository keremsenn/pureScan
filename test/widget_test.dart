import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pure_scan/core/constants/app_constants.dart';
import 'package:pure_scan/main.dart';
import 'package:pure_scan/shared/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> pumpApp(
  WidgetTester tester, {
  required bool onboardingSeen,
}) async {
  SharedPreferences.resetStatic();
  SharedPreferences.setMockInitialValues({'onboarding_seen': onboardingSeen});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const PureScanApp(),
    ),
  );
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('açılıştan sonra ana sayfa ve alt menü gelir', (tester) async {
    await pumpApp(tester, onboardingSeen: true);

    expect(find.text(AppConstants.appName), findsOneWidget);
    expect(find.text('Belge tara'), findsOneWidget);
    expect(find.text('PDF aç'), findsOneWidget);
    expect(find.text('Fotoğraf seç'), findsOneWidget);
    expect(find.text('Rehber'), findsOneWidget);
    expect(find.text('Ayarlar'), findsOneWidget);
  });

  testWidgets('ilk açılışta tanıtım gösterilir ve bitince kaydedilir', (
    tester,
  ) async {
    await pumpApp(tester, onboardingSeen: false);

    expect(find.text('Belgeyi ekleyin'), findsOneWidget);
    await tester.tap(find.text('Atla'));
    await tester.pumpAndSettle();

    expect(find.text('Belge tara'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('onboarding_seen'), isTrue);
  });

  testWidgets('alt menüden rehber ve ayarlar açılır', (tester) async {
    await pumpApp(tester, onboardingSeen: true);

    await tester.tap(find.text('Rehber'));
    await tester.pumpAndSettle();
    expect(find.text('Adım adım'), findsOneWidget);

    await tester.tap(find.text('Ayarlar'));
    await tester.pumpAndSettle();
    expect(find.text('Varsayılan dosya adı'), findsOneWidget);
  });
}
