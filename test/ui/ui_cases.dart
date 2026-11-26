import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pure_scan/app/navigation_bar_inset.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/features/document_editor/presentation/screens/crop_page_screen.dart';
import 'package:pure_scan/features/document_editor/presentation/screens/page_manager_screen.dart';
import 'package:pure_scan/features/document_editor/presentation/widgets/page_actions_sheet.dart';
import 'package:pure_scan/features/guide/presentation/screens/guide_screen.dart';
import 'package:pure_scan/features/intro/presentation/screens/splash_screen.dart';
import 'package:pure_scan/features/intro/presentation/screens/welcome_screen.dart';
import 'package:pure_scan/features/settings/presentation/screens/about_screen.dart';
import 'package:pure_scan/features/settings/presentation/screens/settings_screen.dart';
import 'package:pure_scan/features/home/presentation/screens/home_screen.dart';
import 'package:pure_scan/features/processing/presentation/screens/processing_screen.dart';
import 'package:pure_scan/features/redaction/presentation/screens/redaction_canvas_screen.dart';
import 'package:pure_scan/features/redaction/presentation/screens/review_and_warning_screen.dart';
import 'package:pure_scan/features/share/presentation/screens/result_screen.dart';
import 'package:pure_scan/shared/models/redaction_area.dart';
import 'package:pure_scan/shared/models/scanned_page.dart';
import 'package:pure_scan/shared/models/verification_report.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';
import 'package:pure_scan/shared/providers/processing_provider.dart';
import 'package:pure_scan/shared/providers/settings_provider.dart';

import 'ui_harness.dart';

const UiSize _largePhone = UiSize('412', 412, 915, devicePixelRatio: 2.6);

final UiConfig uiConfig = UiConfig(
  theme: (brightness, platform) => AppTheme.theme,
  sizes: const [UiSize.phone, _largePhone],
  brightnesses: const [Brightness.dark],
  platforms: const [TargetPlatform.android],
  directions: const [TextDirection.ltr],
  shots: const [
    UiVariant(size: UiSize.phone, brightness: Brightness.dark),
    UiVariant(size: UiSize.phone, brightness: Brightness.dark, textScale: 1.3),
    UiVariant(size: _largePhone, brightness: Brightness.dark),
  ],
  wrap: (child) => NavigationBarInset(child: child),
  setUp: _createFakeFiles,
);

late Directory _dir;
late SharedPreferences _prefs;
late List<String> _pageImages;

Future<void> _createFakeFiles() async {
  _dir = await Directory.systemTemp.createTemp('purescan_ui_');
  SharedPreferences.setMockInitialValues({});
  _prefs = await SharedPreferences.getInstance();
  _pageImages = [];
  for (var p = 0; p < 3; p++) {
    final page = img.Image(width: 620, height: 877);
    img.fill(page, color: img.ColorRgb8(250, 249, 245));
    img.drawString(
      page,
      'KIRA SOZLESMESI - SAYFA ${p + 1}',
      font: img.arial24,
      x: 48,
      y: 56,
      color: img.ColorRgb8(20, 20, 20),
    );
    for (var line = 0; line < 30; line++) {
      img.drawString(
        page,
        'Madde ${line + 1}: Kiraci Ayse Yilmaz, TC 1234567890${line % 10}',
        font: img.arial14,
        x: 48,
        y: 120 + line * 24,
        color: img.ColorRgb8(60, 60, 60),
      );
    }
    final file = File('${_dir.path}/sayfa_$p.png')
      ..writeAsBytesSync(img.encodePng(page));
    _pageImages.add(file.path);
  }
  for (final path in _pageImages) {
    final file = FileImage(File(path));
    for (final provider in <ImageProvider>[
      file,
      ResizeImage.resizeIfNeeded(180, null, file),
      ResizeImage.resizeIfNeeded(1600, null, file),
    ]) {
      final done = Completer<void>();
      provider
          .resolve(ImageConfiguration.empty)
          .addListener(
            ImageStreamListener(
              (_, _) => done.isCompleted ? null : done.complete(),
              onError: (_, _) => done.isCompleted ? null : done.complete(),
            ),
          );
      await done.future.timeout(const Duration(seconds: 20), onTimeout: () {});
    }
  }
}

ScannedPage _page(int i, {bool fromPdf = false, String? warning}) =>
    ScannedPage(
      id: 'p$i',
      originalImagePath: _pageImages[i],
      currentImagePath: _pageImages[i],
      width: 620,
      height: 877,
      pageIndex: i,
      sourceDpi: fromPdf ? 75 : null,
      sourcePageIndex: fromPdf ? i : null,
      qualityWarning: warning,
    );

RedactionArea _area(String id, String pageId, Rect r) => RedactionArea(
  id: id,
  pageId: pageId,
  normalizedRect: r,
  createdAt: DateTime(2026, 11, 26, 10),
);

SessionState _session({bool fromPdf = false, bool empty = false}) {
  if (empty) return SessionState(sessionDir: _dir);
  final pages = [
    _page(0, fromPdf: fromPdf),
    _page(
      1,
      fromPdf: fromPdf,
      warning: fromPdf
          ? null
          : 'Sayfa bulanık görünüyor. Yeniden taramanız önerilir.',
    ),
    _page(2, fromPdf: fromPdf),
  ];
  return SessionState(
    sessionDir: _dir,
    pages: pages,
    redactionsMap: {
      'p0': [
        _area('a1', 'p0', const Rect.fromLTRB(0.33, 0.13, 0.78, 0.16)),
        _area('a2', 'p0', const Rect.fromLTRB(0.5, 0.35, 0.86, 0.38)),
      ],
      'p2': [_area('a3', 'p2', const Rect.fromLTRB(0.4, 0.6, 0.86, 0.63))],
    },
    sourcePdfPath: fromPdf ? '${_dir.path}/source.pdf' : null,
  );
}

class _FakeSession extends DocumentSessionNotifier {
  _FakeSession(this.initial);
  final SessionState initial;

  @override
  SessionState build() => initial;
}

class _FakeProcessing extends ProcessingNotifier {
  _FakeProcessing(this.initial);
  final ProcessingState initial;

  @override
  ProcessingState build() => initial;

  @override
  Future<VerificationReport?> processDocument({String? customFileName}) async =>
      null;
}

VerificationReport _report() => VerificationReport(
  canOpen: true,
  pageCountMatch: true,
  expectedPages: 3,
  actualPages: 3,
  redactedAreasAreSolidBlack: true,
  totalAreasVerified: 3,
  noTextLayer: true,
  noHiddenAttachments: true,
  sha256Digest:
      '9f2c4e1a7b3d5f60812a4c6e8b0d2f4a6c8e0b2d4f6a8c0e2b4d6f8a0c2e4b6d',
  finalPdfPath: '${_dir.path}/kira_sozlesmesi_temizlenmis.pdf',
  fileSize: 412734,
  keepsText: true,
);

Widget _scope(
  Widget child, {
  SessionState? session,
  ProcessingState processing = const ProcessingState(),
}) => ProviderScope(
  overrides: [
    documentSessionProvider.overrideWith(
      () => _FakeSession(session ?? const SessionState()),
    ),
    processingProvider.overrideWith(() => _FakeProcessing(processing)),
    sharedPreferencesProvider.overrideWithValue(_prefs),
  ],
  child: child,
);

Future<void> _loadImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      final image = (element.widget as Image).image;
      await precacheImage(
        image,
        element,
      ).timeout(const Duration(seconds: 10), onTimeout: () {});
    }
    // ignore: avoid_print
    print('GORSEL ${find.byType(Image).evaluate().length} resim yuklendi');
  });
  await settleFrames(tester);
}

final List<UiCase> uiCases = [
  UiCase(
    'splash',
    (_) => _scope(const SplashScreen()),
    settle: const Duration(milliseconds: 1500),
  ),
  UiCase('welcome', (_) => _scope(const WelcomeScreen())),
  UiCase('guide', (_) => _scope(const GuideScreen())),
  UiCase('settings', (_) => _scope(const SettingsScreen())),
  UiCase('about', (_) => _scope(const AboutScreen())),
  UiCase('home', (_) => _scope(const HomeScreen())),
  UiCase(
    'pages_scanned',
    (_) => _scope(const PageManagerScreen(), session: _session()),
    act: _loadImages,
  ),
  UiCase(
    'pages_pdf',
    (_) => _scope(const PageManagerScreen(), session: _session(fromPdf: true)),
    act: _loadImages,
  ),
  UiCase(
    'pages_empty',
    (_) => _scope(const PageManagerScreen(), session: _session(empty: true)),
  ),
  UiCase(
    'crop',
    (_) => _scope(const CropPageScreen(pageId: 'p0'), session: _session()),
    act: _loadImages,
  ),
  UiCase(
    'redaction',
    (_) => _scope(const RedactionCanvasScreen(), session: _session()),
    act: _loadImages,
  ),
  UiCase(
    'review_pdf',
    (_) => _scope(
      const ReviewAndWarningScreen(),
      session: _session(fromPdf: true),
    ),
  ),
  UiCase(
    'review_image',
    (_) => _scope(const ReviewAndWarningScreen(), session: _session()),
  ),
  UiCase(
    'processing',
    (_) => _scope(
      const ProcessingScreen(),
      session: _session(),
      processing: const ProcessingState(
        phase: ProcessingPhase.buildingPdf,
        progress: 0.55,
        statusMessage: 'Yeni PDF oluşturuluyor...',
      ),
    ),
  ),
  UiCase(
    'processing_failed',
    (_) => _scope(
      const ProcessingScreen(),
      session: _session(),
      processing: const ProcessingState(
        phase: ProcessingPhase.failed,
        progress: 0.85,
        errorMessage: 'Sayfa 2: seçilen alan görüntüleyicide siyah görünmüyor.',
      ),
    ),
  ),
  UiCase(
    'result',
    (_) => _scope(
      const ResultScreen(),
      session: _session(fromPdf: true),
      processing: ProcessingState(
        phase: ProcessingPhase.completed,
        progress: 1,
        verificationReport: _report(),
      ),
    ),
  ),
];

final List<SheetCase> sheetCases = [
  SheetCase.picker(
    'page_actions',
    (context) => showPageActionsSheet(context, _page(0), 0),
  ),
];
