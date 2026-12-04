import 'package:intl/intl.dart';

/// Conversion between Odoo's wire format for dates and Dart's [DateTime].
///
/// Odoo stores every Datetime field in **UTC** and sends it as a naive
/// string — `2026-09-14 18:30:00`, with no zone marker — then renders it in
/// the user's timezone in the web client. `DateTime.parse` reads a string
/// with no `Z` as *local*, so parsing that value directly gives 18:30 local
/// where Odoo shows 00:00 the next day in, say, IST. That is why a deadline
/// read different in this app than on the web.
///
/// Date fields are a different thing entirely: a plain calendar day with no
/// time and no zone. Converting one is always wrong — it can shift the day.
/// Both shapes are handled here so a caller never has to guess.
class OdooDateTime {
  const OdooDateTime._();

  /// Odoo's datetime wire format.
  static final DateFormat _wireDateTime = DateFormat('yyyy-MM-dd HH:mm:ss');

  /// Odoo's date wire format.
  static final DateFormat _wireDate = DateFormat('yyyy-MM-dd');

  /// True when [value] carries a time component, i.e. it came from a
  /// Datetime field rather than a Date field.
  static bool hasTimeComponent(String? value) {
    if (value == null) return false;
    final trimmed = value.trim();
    return trimmed.length > 10 &&
        (trimmed.contains(' ') || trimmed.contains('T'));
  }

  /// Parses an Odoo value into a **local** [DateTime], or null.
  ///
  /// A datetime is treated as UTC and converted; a bare date is taken at
  /// face value, because a Date field has no timezone to convert from.
  static DateTime? parse(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'false') return null;

    try {
      if (!hasTimeComponent(trimmed)) {
        final date = _wireDate.parseStrict(trimmed.substring(0, 10));
        return DateTime(date.year, date.month, date.day);
      }

      // `parseUtc` is the whole point: the string has no zone marker, and
      // reading it as local is the bug this class exists to prevent.
      final normalised = trimmed.replaceFirst('T', ' ').split('.').first;
      return _wireDateTime.parseUtc(normalised).toLocal();
    } catch (_) {
      // Last resort for any shape not covered above.
      return DateTime.tryParse(trimmed)?.toLocal();
    }
  }

  /// Formats a **local** [DateTime] for a Datetime field: converted to UTC,
  /// `yyyy-MM-dd HH:mm:ss`.
  static String formatDateTime(DateTime local) =>
      _wireDateTime.format(local.toUtc());

  /// Formats a [DateTime] for a Date field: `yyyy-MM-dd`, taken as-is.
  ///
  /// Deliberately *not* converted to UTC — a calendar day has no zone, and
  /// converting can move it to the day before or after.
  static String formatDate(DateTime date) => _wireDate.format(date);

  /// What the user sees for a datetime: `14 Sep 2026, 6:30 PM`, local.
  static String displayDateTime(DateTime local) =>
      DateFormat('d MMM yyyy, h:mm a').format(local);

  /// What the user sees for a date: `14 Sep 2026`.
  static String displayDate(DateTime date) =>
      DateFormat('d MMM yyyy').format(date);

  /// Renders an Odoo value the way the user should read it, picking the
  /// datetime or date form from the value's own shape.
  static String display(String? value) {
    final parsed = parse(value);
    if (parsed == null) return '';
    return hasTimeComponent(value)
        ? displayDateTime(parsed)
        : displayDate(parsed);
  }
}
