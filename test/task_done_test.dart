import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';
import 'package:mobo_todo/features/task%20screen/model/Task_model.dart';

Map<String, dynamic> _row(Map<String, dynamic> extra) => {
  'id': 1,
  'name': 'A task',
  'activity_ids': <int>[],
  'tag_ids': <int>[],
  'user_ids': <int>[],
  ...extra,
};

void main() {
  // Verified against Odoo's own addons/project/models/project_task.py:
  // CLOSED_STATES is {'1_done': 'Done', '1_canceled'/'1_cancelled'} on 17,
  // 18 and 19 alike, and `state` defaults to '01_in_progress'. On 18 and 19
  // `is_closed` exists but is compute+search only — not writable. On 17 it
  // is not on the model at all.
  group('which field says a task is finished', () {
    test('17, 18 and 19 all keep it in state', () {
      for (final major in [17, 18, 19]) {
        expect(OdooVersion.closedField(major), 'state', reason: '$major');
      }
    });

    test('older servers keep it in the boolean', () {
      expect(OdooVersion.closedField(16), 'is_closed');
    });
  });

  group('what marking done writes', () {
    test('17, 18 and 19 all take 1_done', () {
      for (final major in [17, 18, 19]) {
        expect(OdooVersion.doneValue(major), '1_done', reason: '$major');
      }
    });

    test('reopening returns the task to the state Odoo defaults to', () {
      for (final major in [17, 18, 19]) {
        expect(
          OdooVersion.reopenValue(major),
          '01_in_progress',
          reason: '$major',
        );
      }
    });

    test('an older server takes the boolean instead', () {
      expect(OdooVersion.doneValue(16), true);
      expect(OdooVersion.reopenValue(16), false);
    });

    test('done is never written to is_closed on 18 or 19', () {
      // It is computed there with only a search method, so a write would be
      // rejected — `state` is the field to write from 17 on.
      for (final major in [18, 19]) {
        expect(OdooVersion.closedField(major), isNot('is_closed'));
      }
    });
  });

  group('reading the value back', () {
    test('both closed states count as finished', () {
      expect(OdooVersion.isClosedValue('1_done'), isTrue);
      expect(OdooVersion.isClosedValue('1_canceled'), isTrue);
    });

    test('every open state does not', () {
      for (final state in [
        '01_in_progress',
        '02_changes_requested',
        '03_approved',
        '04_waiting_normal',
      ]) {
        expect(OdooVersion.isClosedValue(state), isFalse, reason: state);
      }
    });

    test('the boolean form is read too', () {
      expect(OdooVersion.isClosedValue(true), isTrue);
      expect(OdooVersion.isClosedValue(false), isFalse);
    });

    test('a missing or unreadable value is not finished', () {
      expect(OdooVersion.isClosedValue(null), isFalse);
      expect(OdooVersion.isClosedValue(0), isFalse);
    });
  });

  group('TaskModel', () {
    test('reads done from state', () {
      expect(TaskModel.fromMap(_row({'state': '1_done'})).isDone, isTrue);
      expect(
        TaskModel.fromMap(_row({'state': '01_in_progress'})).isDone,
        isFalse,
      );
    });

    test('reads done from the boolean on an older server', () {
      expect(TaskModel.fromMap(_row({'is_closed': true})).isDone, isTrue);
      expect(TaskModel.fromMap(_row({'is_closed': false})).isDone, isFalse);
    });

    test('a row without either field is open, not done', () {
      // Odoo returns `false` for a field it was not asked for, and the list
      // carried no state field at all before this.
      expect(TaskModel.fromMap(_row({})).isDone, isFalse);
    });

    test('copyWith flips only the flag', () {
      final task = TaskModel.fromMap(
        _row({'state': '01_in_progress', 'name': 'Keep me', 'priority': '1'}),
      );

      final done = task.copyWith(isDone: true);

      expect(done.isDone, isTrue);
      expect(done.name, 'Keep me');
      expect(done.priority, '1');
      expect(done.id, task.id);
    });
  });
}
