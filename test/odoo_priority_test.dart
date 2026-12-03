import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';

void main() {
  // Values taken from Odoo's own addons/project/models/project_task.py:
  //   17, 18 -> [('0','Low'), ('1','High')]
  //   19     -> [('0','Low'), ('1','Medium'), ('2','High'), ('3','Urgent')]
  group('the priority selection project.task defines', () {
    test('17 has the same two values as 18', () {
      // The app used to treat 17 as having no priority field at all, which
      // hid the form row, skipped the field on create, drew no stars on the
      // list card and showed no dashboard tile.
      expect(OdooVersion.priorityValues(17), ['0', '1']);
      expect(OdooVersion.priorityValues(18), ['0', '1']);
    });

    test('19 has four', () {
      expect(OdooVersion.priorityValues(19), ['0', '1', '2', '3']);
    });

    test('a later release is read as 19 rather than as unknown', () {
      expect(OdooVersion.priorityValues(20), ['0', '1', '2', '3']);
    });

    test('an unknown version claims nothing', () {
      expect(OdooVersion.priorityValues(0), isEmpty);
    });
  });

  group('stars', () {
    test('one per value above Low', () {
      expect(OdooVersion.priorityStars(17), 1);
      expect(OdooVersion.priorityStars(18), 1);
      expect(OdooVersion.priorityStars(19), 3);
    });

    test('none while the version is unknown', () {
      expect(OdooVersion.priorityStars(0), 0);
    });
  });

  group('the value written back', () {
    test('a two-value server takes 0 or 1', () {
      expect(OdooVersion.priorityValue(major: 17, selectedIndex: 0), '0');
      expect(OdooVersion.priorityValue(major: 17, selectedIndex: 1), '1');
      expect(OdooVersion.priorityValue(major: 18, selectedIndex: 1), '1');
    });

    test('17 is written, not skipped', () {
      // Returned null for every version <= 17 before, so a task created on
      // 17 never carried the priority the user had picked.
      expect(OdooVersion.priorityValue(major: 17, selectedIndex: 1), isNotNull);
    });

    test('a four-value server takes the whole range', () {
      for (var stars = 0; stars <= 3; stars++) {
        expect(
          OdooVersion.priorityValue(major: 19, selectedIndex: stars),
          '$stars',
        );
      }
    });

    test('more stars than the server has is clamped, not sent as-is', () {
      // A stale star count from the previous account must never become a
      // value the selection does not contain.
      expect(OdooVersion.priorityValue(major: 18, selectedIndex: 3), '1');
      expect(OdooVersion.priorityValue(major: 19, selectedIndex: 9), '3');
    });

    test('nothing is written while the version is unknown', () {
      expect(OdooVersion.priorityValue(major: 0, selectedIndex: 1), isNull);
    });
  });
}
