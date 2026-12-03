import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/utils/odoo_datetime.dart';

void main() {
  _taskFormRoundTrip();

  group('shape detection', () {
    test('tells a Datetime value from a Date value', () {
      expect(OdooDateTime.hasTimeComponent('2026-09-14 18:30:00'), isTrue);
      expect(OdooDateTime.hasTimeComponent('2026-09-14T18:30:00'), isTrue);
      expect(OdooDateTime.hasTimeComponent('2026-09-14'), isFalse);
      expect(OdooDateTime.hasTimeComponent(null), isFalse);
    });
  });

  group('parse', () {
    test('reads a datetime as UTC, not as local', () {
      final parsed = OdooDateTime.parse('2026-09-14 18:30:00')!;

      // The regression: DateTime.parse on a string with no Z reads it as
      // local, so the app showed 18:30 where Odoo showed the converted time.
      expect(parsed.toUtc().hour, 18);
      expect(parsed.toUtc().minute, 30);
      expect(parsed.isUtc, isFalse, reason: 'callers get a local DateTime');
    });

    test('round-trips a datetime through Odoo format unchanged', () {
      const wire = '2026-09-14 18:30:00';
      expect(OdooDateTime.formatDateTime(OdooDateTime.parse(wire)!), wire);
    });

    test('takes a bare date at face value, without shifting the day', () {
      final parsed = OdooDateTime.parse('2026-09-14')!;

      // A Date field has no timezone; converting could move it a day.
      expect(parsed.year, 2026);
      expect(parsed.month, 9);
      expect(parsed.day, 14);
      expect(parsed.hour, 0);
    });

    test('handles the values Odoo sends for an empty field', () {
      expect(OdooDateTime.parse(null), isNull);
      expect(OdooDateTime.parse(''), isNull);
      expect(OdooDateTime.parse('false'), isNull);
    });

    test('tolerates fractional seconds and a T separator', () {
      final a = OdooDateTime.parse('2026-09-14 18:30:00.000')!;
      final b = OdooDateTime.parse('2026-09-14T18:30:00')!;
      expect(a.toUtc().hour, 18);
      expect(b.toUtc().hour, 18);
    });
  });

  group('format', () {
    test('a datetime is converted to UTC on the way out', () {
      final local = DateTime(2026, 9, 14, 18, 30);
      final formatted = OdooDateTime.formatDateTime(local);

      expect(formatted, isNot(contains('T')));
      expect(formatted.length, 19);
      expect(formatted, OdooDateTime.formatDateTime(local));

      final expectedUtc = local.toUtc();
      expect(
        formatted,
        '${expectedUtc.year.toString().padLeft(4, '0')}-'
        '${expectedUtc.month.toString().padLeft(2, '0')}-'
        '${expectedUtc.day.toString().padLeft(2, '0')} '
        '${expectedUtc.hour.toString().padLeft(2, '0')}:'
        '${expectedUtc.minute.toString().padLeft(2, '0')}:00',
      );
    });

    test('a date is NOT converted to UTC', () {
      // Converting a calendar day can move it to the previous or next day.
      expect(OdooDateTime.formatDate(DateTime(2026, 9, 14, 1)), '2026-09-14');
      expect(OdooDateTime.formatDate(DateTime(2026, 9, 14, 23)), '2026-09-14');
    });
  });

  group('display', () {
    test('a bare date shows as-is, with no day shift', () {
      expect(OdooDateTime.display('2026-09-14'), '14 Sep 2026');
    });

    test('a datetime shows the local equivalent of the UTC instant', () {
      const wire = '2026-09-14 18:30:00';
      final expectedLocal = DateTime.utc(2026, 9, 14, 18, 30).toLocal();

      // On a device east of UTC this is a *different day* from the wire
      // value — which is the point: it is what Odoo's own web client shows,
      // and what the app used to get wrong by reading the string as local.
      expect(
        OdooDateTime.display(wire),
        OdooDateTime.displayDateTime(expectedLocal),
      );
      expect(OdooDateTime.display(wire), contains(':'));
    });

    test('empty values render as an empty string', () {
      expect(OdooDateTime.display(null), '');
      expect(OdooDateTime.display('false'), '');
    });

    test('the local rendering differs from a naive read when offset', () {
      const wire = '2026-09-14 18:30:00';
      if (DateTime.now().timeZoneOffset == Duration.zero) return;

      final naive = DateTime.parse(wire); // the old, wrong behaviour
      expect(
        OdooDateTime.parse(wire)!.isAtSameMomentAs(naive),
        isFalse,
        reason: 'reading the wire string as local is the bug being fixed',
      );
    });
  });
}

/// The round trip the task form performs: Odoo value in, picker, Odoo value
/// out — with the user reading a local rendering throughout.
void _taskFormRoundTrip() {
  group('task deadline round trip', () {
    test('an existing deadline opens the picker on the local instant', () {
      const wire = '2026-09-14 18:30:00';

      final forPicker = OdooDateTime.parse(wire)!;
      expect(forPicker.isUtc, isFalse);
      expect(
        forPicker.toUtc(),
        DateTime.utc(2026, 9, 14, 18, 30),
        reason: 'the picker must open on the same instant Odoo stored',
      );
    });

    test('what the user picks is written back in UTC', () {
      final picked = DateTime(2026, 9, 14, 23, 45);
      final wire = OdooDateTime.formatDateTime(picked);

      // Reading it back must land on the same local moment.
      expect(OdooDateTime.parse(wire), picked);
    });

    test('display never shows the raw wire value', () {
      const wire = '2026-09-14 18:30:00';
      expect(
        OdooDateTime.display(wire),
        isNot(contains(wire)),
        reason: 'the field shows a local, human rendering',
      );
    });

    test('a time survives the round trip, not just the date', () {
      final picked = DateTime(2026, 1, 2, 9, 5);
      final restored = OdooDateTime.parse(OdooDateTime.formatDateTime(picked))!;

      expect(restored.hour, 9);
      expect(restored.minute, 5);
    });
  });
}
