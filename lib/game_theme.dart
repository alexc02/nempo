import 'package:flutter/material.dart';

/// Slabs: a black phone that turns into big coloured blocks during play.
abstract final class SlabColors {
  static const ink = Color(0xFF0B0B0C);
  static const surface = Color(0xFF1E1E21);
  static const raised = Color(0xFF27272A);
  static const line = Color(0xFF3F3F46);
  static const text = Color(0xFFFFFFFF);
  static const muted = Color(0xFFA1A1AA);
  static const faint = Color(0xFF71717A);

  /// The holder's band, the main actions, and danger.
  static const hot = Color(0xFFFF3B1F);

  /// The second action, and the boom flash.
  static const light = Color(0xFFF4F4F5);

  static const paused = Color(0xFF1F2430);
  static const pausedAccent = Color(0xFF8FB8FF);
  static const pausedMuted = Color(0xFFAEB6C4);

  static const error = Color(0xFFFF8C85);
  static const errorSurface = Color(0xFF3A1512);

  /// Every player colour is light enough for [ink] text on it.
  static const players = [
    Color(0xFFFFB020),
    Color(0xFF2F80FF),
    Color(0xFF9B6BFF),
    Color(0xFF22C55E),
    Color(0xFFFF4FA3),
    Color(0xFF14D3E0),
    Color(0xFFA3E635),
    Color(0xFFF4F4F5),
  ];

  /// Each player keeps the colour of their seat in lobby join order.
  static Color player(List<String> roster, String name) {
    final index = roster.indexOf(name);
    return players[(index < 0 ? 0 : index) % players.length];
  }
}

abstract final class SlabText {
  static const display = TextStyle(
    fontFamily: 'Anton',
    height: 0.95,
    letterSpacing: 0.5,
  );

  static const label = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
  );
}

/// The app-wide theme, so dialogs, sheets and fields match the slabs.
ThemeData slabTheme() {
  const scheme = ColorScheme.dark(
    primary: SlabColors.hot,
    onPrimary: SlabColors.ink,
    secondary: SlabColors.hot,
    onSecondary: SlabColors.ink,
    surface: SlabColors.surface,
    onSurface: SlabColors.text,
    onSurfaceVariant: SlabColors.muted,
    outline: SlabColors.line,
    error: SlabColors.error,
  );
  const square = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: SlabColors.ink,
    dialogTheme: const DialogThemeData(
      backgroundColor: SlabColors.surface,
      shape: square,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: SlabColors.surface,
      shape: RoundedRectangleBorder(),
      showDragHandle: true,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: SlabColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
