import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppSpace {
  AppSpace._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

class AppRadius {
  AppRadius._();

  static const double control = 8;
  static const double card = 12;
  static const double sheet = 16;
}

class AppTheme {
  AppTheme._();

  static const String fontFamily = 'IBMPlexSans';
  static const String monoFamily = 'IBMPlexMono';

  static const Color paper = Color(0xFF0B1220);
  static const Color surface = Color(0xFF131C2E);
  static const Color sunken = Color(0xFF080D18);
  static const Color line = Color(0xFF24304A);
  static const Color ink = Color(0xFFEEF2F8);
  static const Color inkSecondary = Color(0xFFB4BDCC);
  static const Color inkMuted = Color(0xFF8A95A8);
  static const Color accent = Color(0xFFFFB020);
  static const Color onAccent = Color(0xFF1A1200);
  static const Color accentSoft = Color(0xFF3A2C10);
  static const Color success = Color(0xFF3DD68C);
  static const Color successSoft = Color(0xFF12291F);
  static const Color warning = Color(0xFFF7C948);
  static const Color warningSoft = Color(0xFF2F2812);
  static const Color danger = Color(0xFFFF7B7B);
  static const Color dangerSoft = Color(0xFF3A1A20);
  static const Color outline = Color(0xFF7581A0);
  static const Color low = Color(0xFF0F1726);
  static const Color container = Color(0xFF172236);
  static const Color highest = Color(0xFF1F2B42);
  static const Color strongLine = Color(0xFF3A4763);
  static const Color redaction = Color(0xFF121212);

  static const TextStyle mono = TextStyle(
    fontFamily: monoFamily,
    fontSize: 12,
    height: 1.4,
    color: inkMuted,
  );

  static ThemeData get theme {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: accentSoft,
      onPrimaryContainer: accent,
      secondary: inkSecondary,
      onSecondary: paper,
      secondaryContainer: sunken,
      onSecondaryContainer: ink,
      tertiary: success,
      onTertiary: paper,
      tertiaryContainer: successSoft,
      onTertiaryContainer: success,
      error: danger,
      onError: paper,
      errorContainer: dangerSoft,
      onErrorContainer: danger,
      surface: paper,
      onSurface: ink,
      onSurfaceVariant: inkSecondary,
      surfaceContainerLowest: surface,
      surfaceContainerLow: low,
      surfaceContainer: container,
      surfaceContainerHigh: sunken,
      surfaceContainerHighest: highest,
      outline: outline,
      outlineVariant: line,
      inverseSurface: ink,
      onInverseSurface: paper,
      inversePrimary: accentSoft,
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: Colors.transparent,
    );

    TextStyle style(double size, FontWeight weight, {double height = 1.4}) =>
        TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: weight,
          height: height,
          color: ink,
        );

    final textTheme = TextTheme(
      displaySmall: style(32, FontWeight.w500, height: 1.2),
      headlineSmall: style(24, FontWeight.w500, height: 1.25),
      titleLarge: style(20, FontWeight.w500, height: 1.3),
      titleMedium: style(16, FontWeight.w500),
      titleSmall: style(14, FontWeight.w500),
      bodyLarge: style(16, FontWeight.w400, height: 1.5),
      bodyMedium: style(14, FontWeight.w400, height: 1.5),
      bodySmall: style(
        12,
        FontWeight.w400,
        height: 1.45,
      ).copyWith(color: inkMuted),
      labelLarge: style(14, FontWeight.w500),
      labelMedium: style(12, FontWeight.w500),
      labelSmall: style(11, FontWeight.w500),
    );

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
    );
    const controlPadding = EdgeInsets.symmetric(
      horizontal: AppSpace.lg,
      vertical: AppSpace.sm,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: paper,
      splashFactory: InkSparkle.splashFactory,
      dividerTheme: const DividerThemeData(color: line, space: 1, thickness: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: paper,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: style(18, FontWeight.w500),
        iconTheme: const IconThemeData(color: ink, size: 22),
        actionsIconTheme: const IconThemeData(color: ink, size: 22),
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: paper,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: line),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          disabledBackgroundColor: sunken,
          disabledForegroundColor: inkMuted,
          elevation: 0,
          minimumSize: const Size(64, 48),
          padding: controlPadding,
          shape: controlShape,
          textStyle: style(15, FontWeight.w500),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          minimumSize: const Size(64, 48),
          padding: controlPadding,
          shape: controlShape,
          textStyle: style(15, FontWeight.w500),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: strongLine),
          minimumSize: const Size(64, 48),
          padding: controlPadding,
          shape: controlShape,
          textStyle: style(15, FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          minimumSize: const Size(48, 48),
          shape: controlShape,
          textStyle: style(14, FontWeight.w500),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size(48, 48),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(onAccent),
        side: const BorderSide(color: outline, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: surface,
          foregroundColor: inkSecondary,
          selectedBackgroundColor: accentSoft,
          selectedForegroundColor: accent,
          side: const BorderSide(color: line),
          textStyle: style(14, FontWeight.w500),
          shape: controlShape,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: sunken,
        circularTrackColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: style(14, FontWeight.w400).copyWith(color: paper),
        actionTextColor: accentSoft,
        behavior: SnackBarBehavior.floating,
        shape: controlShape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
        ),
        titleTextStyle: style(20, FontWeight.w500),
        contentTextStyle: style(
          14,
          FontWeight.w400,
        ).copyWith(color: inkSecondary),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        textStyle: style(14, FontWeight.w400),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          side: const BorderSide(color: line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: const BorderSide(color: strongLine),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: const BorderSide(color: strongLine),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: const BorderSide(color: accent, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: accentSoft,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? accent : inkMuted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => style(12, FontWeight.w500).copyWith(
            color: states.contains(WidgetState.selected) ? ink : inkMuted,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: strongLine,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet * 1.5),
          ),
        ),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        textColor: ink,
        collapsedTextColor: ink,
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: inkSecondary,
        textColor: ink,
        minVerticalPadding: AppSpace.sm,
      ),
    );
  }
}
