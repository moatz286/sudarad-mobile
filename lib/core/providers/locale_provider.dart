import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/storage_service.dart';

const _kSupportedLanguageCodes = ['en', 'ar'];

/// Resolves the initial locale: a stored preference if one exists,
/// otherwise the device's locale (falling back to English when the device
/// language isn't one we support).
Locale _initialLocale() {
  final stored = StorageService.instance.language;
  if (stored != null && _kSupportedLanguageCodes.contains(stored)) {
    return Locale(stored);
  }

  final deviceLanguageCode = PlatformDispatcher.instance.locale.languageCode;
  if (_kSupportedLanguageCodes.contains(deviceLanguageCode)) {
    return Locale(deviceLanguageCode);
  }

  return const Locale('en');
}

/// Holds the app's current UI locale (English/Arabic) and persists it via
/// [StorageService] so the choice survives restarts.
class LocaleNotifier extends StateNotifier<Locale> {
  /// [initialLocale] lets tests supply a fixed starting locale, bypassing
  /// [_initialLocale]'s read of [StorageService] (which needs Hive opened
  /// first) — production code never passes it.
  LocaleNotifier([Locale? initialLocale]) : super(initialLocale ?? _initialLocale());

  void setLocale(Locale locale) {
    if (!_kSupportedLanguageCodes.contains(locale.languageCode)) return;
    state = locale;
    StorageService.instance.setLanguage(locale.languageCode);
  }
}

final localeProvider = StateNotifierProvider<LocaleNotifier, Locale>((ref) {
  return LocaleNotifier();
});
