import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';

void main() {
  group('majorOf', () {
    test('reads the real strings Odoo reports', () {
      expect(OdooVersion.majorOf('17.0+e'), 17);
      expect(OdooVersion.majorOf('19.0'), 19);
      expect(OdooVersion.majorOf('18.0+e'), 18);
      // Odoo Online prefixes with saas~, which an anchored ^(\d+) misses.
      expect(OdooVersion.majorOf('saas~17.4+e'), 17);
      expect(OdooVersion.majorOf(''), 0);
      expect(OdooVersion.majorOf(null), 0);
    });

    test('never equals the bare major string the old checks compared to', () {
      // The regression: `serverVersion == "17"` was false for every real
      // server, so the state/is_closed branch never fired.
      for (final raw in ['17.0+e', 'saas~17.4+e', '17.0']) {
        expect(raw == '17', isFalse);
        expect(OdooVersion.majorOf(raw), 17);
      }
    });
  });

  group('task state domain', () {
    test('17 and later use state, earlier use is_closed', () {
      expect(OdooVersion.usesStateField(16), isFalse);
      expect(OdooVersion.usesStateField(17), isTrue);
      expect(OdooVersion.usesStateField(19), isTrue);

      expect(OdooVersion.openTaskLeaf(16), ['is_closed', '!=', true]);
      expect(OdooVersion.openTaskLeaf(17).first, 'state');
      expect(OdooVersion.closedTaskLeaf(16), ['is_closed', '=', true]);
      expect(OdooVersion.closedTaskLeaf(19).first, 'state');
    });
  });

  group('priorityValue', () {
    test('matches what each server accepts', () {
      // 17 returned null here, on the belief that it has no priority field.
      // Odoo's own project_task.py gives 17 the same two-value selection as
      // 18 — see odoo_priority_test.dart for the full table.
      expect(OdooVersion.priorityValue(major: 17, selectedIndex: 1), '1');
      expect(OdooVersion.priorityValue(major: 18, selectedIndex: 0), '0');
      expect(OdooVersion.priorityValue(major: 18, selectedIndex: 2), '1');
      expect(OdooVersion.priorityValue(major: 19, selectedIndex: 2), '2');
    });
  });
}
