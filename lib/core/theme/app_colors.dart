import 'package:flutter/material.dart';

/// Kerala-inspired palette. No blues, purples or neons.
abstract final class AppColors {
  static const forest = Color(0xFF2F5D3A);
  static const forestDeep = Color(0xFF1F4029);
  static const forestSoft = Color(0xFFDCE8D9);
  static const terracotta = Color(0xFFC4623D);
  static const terracottaSoft = Color(0xFFF3DCCF);
  static const gold = Color(0xFFC9A24A);
  static const goldSoft = Color(0xFFF4EAD0);
  static const ivory = Color(0xFFF7F1E3);
  static const naturalWhite = Color(0xFFFFFCF6);
  static const ink = Color(0xFF22301F);
  static const inkMuted = Color(0xFF5C6657);
  static const line = Color(0xFFE6DFCD);
  static const danger = Color(0xFFA83A2B);

  /// Darker gold and terracotta for words. The plain ones are for icons and
  /// fills; as text on a light card they are too faint to read comfortably.
  static const goldText = Color(0xFF7D5F18);
  static const terracottaText = Color(0xFF96421F);
}
