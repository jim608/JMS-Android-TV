import 'package:material_ui/material_ui.dart';

/// The modern TV surfaces stay legible over artwork and arbitrary video frames.
abstract final class TvPalette {
  static const canvas = Color(0xFF090B0F);
  static const panel = Color(0xFF1B2026);
  static const glass = Color(0xB01B2026);
  static const accent = Color(0xFFA8EAF0);
  static const muted = Color(0xFFB7BFC8);

  // Keep scrolling titles out of the controls, then soften the lower edge.
  static const pinnedBarBackground = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [canvas, canvas, Color(0x00090B0F)],
      stops: [0, 0.93, 1],
    ),
  );
}
