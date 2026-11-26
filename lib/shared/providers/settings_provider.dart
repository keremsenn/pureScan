import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/file_utils.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('SharedPreferences main içinde verilir.'),
);

class AppSettings {
  final bool onboardingSeen;
  final String defaultFileName;

  const AppSettings({
    this.onboardingSeen = false,
    this.defaultFileName = AppConstants.defaultOutputFileName,
  });

  String get defaultFileStem =>
      defaultFileName.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');

  AppSettings copyWith({bool? onboardingSeen, String? defaultFileName}) =>
      AppSettings(
        onboardingSeen: onboardingSeen ?? this.onboardingSeen,
        defaultFileName: defaultFileName ?? this.defaultFileName,
      );
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _onboardingKey = 'onboarding_seen';
  static const _fileNameKey = 'default_file_name';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return AppSettings(
      onboardingSeen: prefs.getBool(_onboardingKey) ?? false,
      defaultFileName: FileUtils.sanitizePdfFileName(
        prefs.getString(_fileNameKey),
      ),
    );
  }

  Future<void> setOnboardingSeen(bool seen) async {
    await _prefs.setBool(_onboardingKey, seen);
    state = state.copyWith(onboardingSeen: seen);
  }

  Future<void> setDefaultFileName(String raw) async {
    final name = FileUtils.sanitizePdfFileName(raw);
    await _prefs.setString(_fileNameKey, name);
    state = state.copyWith(defaultFileName: name);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
