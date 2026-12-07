// GUIDE: Saves app settings on the phone (SharedPreferences).
// TAGALOG: Sine-save ang settings ng app sa phone.

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/ai/scan_processing_mode.dart';
import '../../models/braille/braille_mode.dart';
import 'braille_mode_settings.dart';

// Text size choices (Pagpipilian ng laki ng text)
enum AppTextSize { defaultSize, large, extraLarge }

// Faster or more accurate (Mas mabilis o mas tama)
enum RecognitionPreference { faster, moreAccurate }

class SettingsService {
  SettingsService._();

  static const String _textSizeKey = 'settings_text_size';
  static const String _highContrastKey = 'settings_high_contrast';
  static const String _reduceAnimationsKey = 'settings_reduce_animations';
  static const String _hapticFeedbackKey = 'settings_haptic_feedback';
  static const String _preserveLayoutKey = 'settings_preserve_layout';
  static const String _autoSaveScansKey = 'settings_auto_save_scans';
  static const String _brailleModeKey = 'settings_braille_mode';
  static const String _scanModeKey = 'settings_scan_mode';
  static const String _onlinePrivacyAcceptedKey =
      'settings_online_privacy_accepted';

  // Stored by the earlier "Contracted UEB" switch, which had no effect.
  // Only removed on reset.
  static const String _legacyContractedUebKey = 'settings_contracted_ueb';
  static const String _recognitionPreferenceKey =
      'settings_recognition_preference';

  static Future<SharedPreferences> get _preferences async {
    return SharedPreferences.getInstance();
  }

  // ==========================
  // Text Size
  // ==========================

  // Each setting has a get (read) and set (save) (Bawat setting may get at set)
  static Future<AppTextSize> getTextSize() async {
    final SharedPreferences preferences = await _preferences;
    final String? storedValue = preferences.getString(_textSizeKey);

    return AppTextSize.values.firstWhere(
      (AppTextSize value) => value.name == storedValue,
      orElse: () => AppTextSize.defaultSize,
    );
  }

  static Future<void> setTextSize(AppTextSize value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setString(_textSizeKey, value.name);
  }

  // ==========================
  // Accessibility
  // ==========================

  static Future<bool> getHighContrastEnabled() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getBool(_highContrastKey) ?? false;
  }

  static Future<void> setHighContrastEnabled(bool value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(_highContrastKey, value);
  }

  static Future<bool> getReduceAnimationsEnabled() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getBool(_reduceAnimationsKey) ?? false;
  }

  static Future<void> setReduceAnimationsEnabled(bool value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(_reduceAnimationsKey, value);
  }

  static Future<bool> getHapticFeedbackEnabled() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getBool(_hapticFeedbackKey) ?? true;
  }

  static Future<void> setHapticFeedbackEnabled(bool value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(_hapticFeedbackKey, value);
  }

  // ==========================
  // Scanning
  // ==========================

  static Future<bool> getPreserveLayoutEnabled() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getBool(_preserveLayoutKey) ?? true;
  }

  static Future<void> setPreserveLayoutEnabled(bool value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(_preserveLayoutKey, value);
  }

  static Future<bool> getAutoSaveScansEnabled() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getBool(_autoSaveScansKey) ?? true;
  }

  static Future<void> setAutoSaveScansEnabled(bool value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(_autoSaveScansKey, value);
  }

  static Future<RecognitionPreference> getRecognitionPreference() async {
    final SharedPreferences preferences = await _preferences;
    final String? storedValue = preferences.getString(
      _recognitionPreferenceKey,
    );

    return RecognitionPreference.values.firstWhere(
      (RecognitionPreference value) => value.name == storedValue,
      orElse: () => RecognitionPreference.faster,
    );
  }

  static Future<void> setRecognitionPreference(
    RecognitionPreference value,
  ) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setString(_recognitionPreferenceKey, value.name);
  }

  // Online or offline scan mode (Online o offline na mode)
  /// The teacher's last choice of where to scan. Missing means Online.
  /// Guests always scan on the device, whatever is stored here.
  static Future<ScanProcessingMode> getScanMode() async {
    final SharedPreferences preferences = await _preferences;
    return ScanProcessingMode.fromWireName(preferences.getString(_scanModeKey));
  }

  static Future<void> setScanMode(ScanProcessingMode mode) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setString(_scanModeKey, mode.wireName);
  }

  // Did the user accept the online privacy note? (Tinanggap ba ang privacy?)
  /// Whether the teacher has accepted the notice that online scans are
  /// processed by a third-party service.
  static Future<bool> getOnlinePrivacyAccepted() async {
    final SharedPreferences preferences = await _preferences;
    return preferences.getBool(_onlinePrivacyAcceptedKey) ?? false;
  }

  static Future<void> setOnlinePrivacyAccepted(bool value) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setBool(_onlinePrivacyAcceptedKey, value);
  }

  // ==========================
  // Braille
  // ==========================

  // UEB or Nemeth (UEB o Nemeth)
  /// The remembered default Braille mode. Missing or unknown values mean
  /// Braille 2 (contracted). The old "Contracted UEB" switch never affected
  /// translation, so its stored value is ignored.
  static Future<BrailleMode> getBrailleMode() async {
    final SharedPreferences preferences = await _preferences;
    return BrailleMode.fromWireName(preferences.getString(_brailleModeKey));
  }

  /// Saves [mode] and makes it the default for screens opened from now on.
  static Future<void> setBrailleMode(BrailleMode mode) async {
    final SharedPreferences preferences = await _preferences;
    await preferences.setString(_brailleModeKey, mode.wireName);
    BrailleModeSettings.defaultMode.value = mode;
  }

  // ==========================
  // Reset
  // ==========================

  // Back to defaults (Ibalik sa default)
  static Future<void> resetSettings() async {
    final SharedPreferences preferences = await _preferences;

    await Future.wait(<Future<bool>>[
      preferences.remove(_textSizeKey),
      preferences.remove(_highContrastKey),
      preferences.remove(_reduceAnimationsKey),
      preferences.remove(_hapticFeedbackKey),
      preferences.remove(_preserveLayoutKey),
      preferences.remove(_autoSaveScansKey),
      preferences.remove(_brailleModeKey),
      preferences.remove(_legacyContractedUebKey),
      preferences.remove(_recognitionPreferenceKey),
      preferences.remove(_scanModeKey),
      // After a reset the privacy notice is shown again.
      preferences.remove(_onlinePrivacyAcceptedKey),
    ]);

    BrailleModeSettings.defaultMode.value = BrailleMode.defaultMode;
  }
}
