import 'package:shared_preferences/shared_preferences.dart';

import 'secure_storage_service.dart';

/// Makes a fresh install start empty on both platforms.
///
/// Uninstalling wipes SharedPreferences and the Isar files on iOS and Android,
/// but the iOS Keychain (where [SecureStorageService] keeps saved passwords)
/// survives an uninstall. So a reinstall would find passwords for accounts the
/// app no longer knows about. SharedPreferences is the reliable "this install
/// has run before" signal: it is gone after an uninstall and kept on an update.
class FreshInstallGuard {
  static const _ranBeforeKey = 'install_initialized';

  /// Clears secure storage when this looks like a fresh install.
  ///
  /// An update of an app version that predates this guard has no marker yet
  /// but does have other preferences, so it is marked rather than wiped —
  /// otherwise every existing user would be signed out by the update.
  ///
  /// [clearSecureStorage] is injectable for tests.
  static Future<void> run({Future<void> Function()? clearSecureStorage}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_ranBeforeKey) ?? false) return;

      final isUpdateFromOlderVersion = prefs.getKeys().isNotEmpty;
      if (!isUpdateFromOlderVersion) {
        await (clearSecureStorage ?? SecureStorageService.instance.clearAll)();
      }
      await prefs.setBool(_ranBeforeKey, true);
    } catch (_) {
      // Never block app start on this; the worst case is the old behaviour.
    }
  }
}
