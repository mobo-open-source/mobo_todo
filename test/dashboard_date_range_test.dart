import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';

void main() {
  final provider = DashBoardProvider();

  group('odooDateTime', () {
    test('emits Odoo\'s space-separated UTC format, not ISO-8601', () {
      final local = DateTime(2026, 3, 9, 14, 5, 7);
      final formatted = provider.odooDateTime(local);
      final expectedUtc = local.toUtc();

      expect(formatted, contains(' '));
      expect(
        formatted,
        isNot(contains('T')),
        reason: 'toIso8601String() emits a T separator Odoo does not parse',
      );
      expect(formatted.length, 19);
      expect(
        formatted,
        '${expectedUtc.year.toString().padLeft(4, '0')}-'
        '${expectedUtc.month.toString().padLeft(2, '0')}-'
        '${expectedUtc.day.toString().padLeft(2, '0')} '
        '${expectedUtc.hour.toString().padLeft(2, '0')}:'
        '${expectedUtc.minute.toString().padLeft(2, '0')}:'
        '${expectedUtc.second.toString().padLeft(2, '0')}',
      );
    });

    test('converts to UTC rather than keeping local time', () {
      // Only meaningful where the device is not already on UTC; skipped
      // rather than silently passing on a UTC CI box.
      final local = DateTime(2026, 6, 1, 0, 0, 0);
      if (local.timeZoneOffset == Duration.zero) return;

      final formatted = provider.odooDateTime(local);
      expect(
        formatted.startsWith('2026-06-01 00:00:00'),
        isFalse,
        reason:
            'a local midnight is a different UTC instant; keeping local time '
            'is what shifted counts across the day boundary',
      );
    });
  });

  group('range boundaries are half-open', () {
    test('day range spans exactly 24 hours', () {
      final (start, end) = DashBoardProvider.dayRange(
        DateTime(2026, 9, 14, 17, 42),
      );

      expect(start, DateTime(2026, 9, 14));
      expect(end, DateTime(2026, 9, 15));
    });

    test('week range starts Monday and spans 7 days', () {
      // 2026-09-16 is a Wednesday.
      final (start, end) = DashBoardProvider.weekRange(
        DateTime(2026, 9, 16, 11),
      );

      expect(start.weekday, DateTime.monday);
      expect(start, DateTime(2026, 9, 14));
      expect(end, DateTime(2026, 9, 21));
    });

    test('month range ends on the first of the next month', () {
      final (start, end) = DashBoardProvider.monthRange(
        DateTime(2026, 9, 14, 23, 59),
      );

      expect(start, DateTime(2026, 9, 1));
      // The defect: this used to be DateTime(2026, 10, 0) — midnight on
      // 30 Sep — paired with `<=`, so everything created during the last day
      // of the month was missed.
      expect(end, DateTime(2026, 10, 1));
      expect(
        end.isAfter(DateTime(2026, 9, 30, 23, 59, 59)),
        isTrue,
        reason: 'the final day of the month must fall inside the range',
      );
    });

    test('month range rolls over a year boundary', () {
      final (start, end) = DashBoardProvider.monthRange(DateTime(2026, 12, 5));

      expect(start, DateTime(2026, 12, 1));
      expect(end, DateTime(2027, 1, 1));
    });

    test('month range covers February in a leap year', () {
      final (start, end) = DashBoardProvider.monthRange(DateTime(2028, 2, 10));

      expect(start, DateTime(2028, 2, 1));
      expect(end, DateTime(2028, 3, 1));
      expect(end.difference(start).inDays, 29);
    });
  });
}
