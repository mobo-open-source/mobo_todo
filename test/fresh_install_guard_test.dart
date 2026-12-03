import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/services/fresh_install_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late int clears;
  Future<void> clear() async => clears++;

  setUp(() => clears = 0);

  test('fresh install (empty preferences) clears secure storage once', () async {
    SharedPreferences.setMockInitialValues({});

    await FreshInstallGuard.run(clearSecureStorage: clear);
    expect(clears, 1);

    await FreshInstallGuard.run(clearSecureStorage: clear);
    expect(clears, 1, reason: 'marker set, so later launches must not wipe');
  });

  test('update from a version without the marker keeps secure storage', () async {
    SharedPreferences.setMockInitialValues({'biometric_enabled': true});

    await FreshInstallGuard.run(clearSecureStorage: clear);
    expect(clears, 0);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('install_initialized'), isTrue);
  });

  test('a failing clear does not throw', () async {
    SharedPreferences.setMockInitialValues({});
    await FreshInstallGuard.run(
      clearSecureStorage: () async => throw Exception('keychain unavailable'),
    );
  });
}
