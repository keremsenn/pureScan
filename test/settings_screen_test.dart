import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/features/settings/presentation/screens/settings_screen.dart';
import 'package:pure_scan/shared/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> pumpSettings(WidgetTester tester) async {
  SharedPreferences.resetStatic();
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(theme: AppTheme.theme, home: const SettingsScreen()),
    ),
  );
  await tester.tap(find.text('Varsayılan dosya adı'));
  await tester.pumpAndSettle();
  return prefs;
}

void main() {
  testWidgets('dosya adı kaydedilir ve hata çıkmaz', (tester) async {
    final prefs = await pumpSettings(tester);
    await tester.enterText(find.byType(TextField), 'kira sozlesmesi');
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(prefs.getString('default_file_name'), 'kira_sozlesmesi.pdf');
    expect(find.text('kira_sozlesmesi.pdf'), findsOneWidget);
  });

  testWidgets('vazgeçince ad değişmez ve hata çıkmaz', (tester) async {
    final prefs = await pumpSettings(tester);
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(prefs.getString('default_file_name'), isNull);
  });
}
