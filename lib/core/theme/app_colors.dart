import 'package:flutter/material.dart';

/// Sudarad dark theme palette. Mirrors the tokens used in the web frontend's
/// dark theme retrofit (sudarad-frontend/src/index.css) so both clients match.
class AppColors {
  AppColors._();

  static const Color background = Color(0xFF07090F);
  static const Color surface = Color(0xFF111827);
  static const Color surfaceAlt = Color(0xFF0D1420);
  static const Color border = Color(0xFF1E2D45);
  static const Color borderLight = Color(0xFF243247);

  static const Color primary = Color(0xFF3B82F6);
  static const Color primaryDark = Color(0xFF2563EB);
  static const Color cyan = Color(0xFF22D3EE);
  static const Color indigo = Color(0xFF6366F1);
  static const Color green = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color rose = Color(0xFFF43F5E);
  static const Color purple = Color(0xFFA855F7);

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  static const Color success = green;
  static const Color warning = amber;
  static const Color danger = rose;
  static const Color info = primary;

  /// Colors for the four backend-supported modalities.
  static const Map<String, Color> modalityColors = {
    'CT': cyan,
    'MRI': primary,
    'XRAY': purple,
    'FLUOROSCOPY': green,
  };

  static Color modalityColor(String modality) =>
      modalityColors[modality] ?? textSecondary;

  static Color statusColor(String status) {
    switch (status) {
      case 'PENDING':
        return warning;
      case 'CLAIMED':
      case 'IN_PROGRESS':
        return primary;
      case 'COMPLETED':
      case 'UPLOADED':
        return success;
      case 'REBOUND':
      case 'CANCELLED':
        return danger;
      case 'URGENT':
        return danger;
      case 'DRAFT':
        return warning;
      case 'FINAL':
        return success;
      case 'AMENDED':
        return indigo;
      default:
        return textSecondary;
    }
  }
}
