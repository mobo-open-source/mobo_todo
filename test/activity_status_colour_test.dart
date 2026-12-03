import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';

void main() {
  group('activity state colours', () {
    test('each Odoo activity_state maps to its semantic colour', () {
      expect(
        StatusColors.forActivityState('planned'),
        StatusColors.statusGreen,
      );
      expect(
        StatusColors.forActivityState('tomorrow'),
        StatusColors.statusGreen,
      );
      expect(StatusColors.forActivityState('today'), StatusColors.statusOrange);
      expect(StatusColors.forActivityState('overdue'), StatusColors.statusRed);
    });

    test('an unknown or missing state falls back to grey, not a guess', () {
      // The bug this prevents: the badge and the icon beside it used
      // different ternaries, so an unrecognised state drew an orange circle
      // under a red badge.
      expect(StatusColors.forActivityState(null), StatusColors.statusGrey);
      expect(StatusColors.forActivityState(''), StatusColors.statusGrey);
      expect(
        StatusColors.forActivityState('something_new'),
        StatusColors.statusGrey,
      );
    });

    test('matching is case and whitespace insensitive', () {
      expect(
        StatusColors.forActivityState('  Overdue '),
        StatusColors.statusRed,
      );
      expect(StatusColors.forActivityState('TODAY'), StatusColors.statusOrange);
    });

    test('labels match the colours', () {
      expect(StatusColors.labelForActivityState('planned'), 'Planned');
      expect(StatusColors.labelForActivityState('today'), 'Today');
      expect(StatusColors.labelForActivityState('overdue'), 'Overdue');
      expect(StatusColors.labelForActivityState('nonsense'), '');
    });
  });

  group('counts collapse to the most urgent state', () {
    test('overdue outranks today, today outranks planned', () {
      expect(
        StatusColors.activityStateForCounts(overdue: 2, today: 5),
        'overdue',
      );
      expect(
        StatusColors.activityStateForCounts(overdue: 0, today: 3),
        'today',
      );
      expect(
        StatusColors.activityStateForCounts(overdue: 0, today: 0),
        'planned',
      );
    });

    test('count-driven and record-driven indicators agree', () {
      // The summary widgets colour from counts, the cards from a record.
      // Both go through forActivityState, so they cannot disagree.
      final fromCounts = StatusColors.forActivityState(
        StatusColors.activityStateForCounts(overdue: 1, today: 0),
      );
      final fromRecord = StatusColors.forActivityState('overdue');
      expect(fromCounts, fromRecord);
    });
  });

  group('every status colour is a defined token', () {
    test('none of them is a raw Material colour', () {
      const tokens = [
        StatusColors.statusGreen,
        StatusColors.statusBlue,
        StatusColors.statusOrange,
        StatusColors.statusRed,
        StatusColors.statusTeal,
        StatusColors.statusGrey,
      ];
      for (final token in tokens) {
        expect(
          token,
          isNot(isA<MaterialColor>()),
          reason: 'status tokens are fixed colours, not Material swatches',
        );
      }
    });
  });
}
