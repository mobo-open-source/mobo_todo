/// Server-version helpers for the handful of places where `project.task`
/// changed shape between Odoo releases.
///
/// These used to be written inline as `if (serverVersion == "17")`, which
/// never matched: `OdooSession.serverVersion` is the server's own string —
/// `"17.0+e"`, `"19.0"`, `"saas~17.4+e"` — and is never the bare major
/// number. Every one of those branches was dead, so each call site silently
/// took its `else` path and queried `is_closed` on servers that no longer
/// have the field, which is why the dashboard counts came back as zero.
class OdooVersion {
  const OdooVersion._();

  /// The major version number in [rawServerVersion], or 0 when it can't be
  /// read.
  ///
  /// Matches the first run of digits anywhere in the string rather than
  /// anchoring at the start, so the `saas~17.4+e` form used by Odoo Online
  /// resolves to 17 instead of 0.
  static int majorOf(String? rawServerVersion) {
    if (rawServerVersion == null || rawServerVersion.isEmpty) return 0;
    final match = RegExp(r'(\d+)').firstMatch(rawServerVersion);
    return match != null ? int.tryParse(match.group(1)!) ?? 0 : 0;
  }

  /// True when `project.task` exposes the `state` selection field.
  ///
  /// Odoo 17 replaced the boolean `is_closed` with `state`, so a domain
  /// built for one raises "Invalid field" on the other.
  static bool usesStateField(int major) => major >= 17;

  /// Domain leaf selecting tasks that are **not** finished.
  static List<dynamic> openTaskLeaf(int major) => usesStateField(major)
      ? [
          'state',
          'not in',
          ['1_done', '1_canceled'],
        ]
      : ['is_closed', '!=', true];

  /// Domain leaf selecting tasks that **are** finished.
  static List<dynamic> closedTaskLeaf(int major) => usesStateField(major)
      ? [
          'state',
          'in',
          ['1_done', '1_canceled'],
        ]
      : ['is_closed', '=', true];

  /// The `project.task` field that says whether a task is finished.
  ///
  /// `state` on 17 and later. On 18 and 19 `is_closed` still exists but is
  /// `compute='_compute_is_closed'` with only a `search` method — it is
  /// neither stored nor writable, so marking a task done has to write
  /// `state`. On 17 the field is not on the model at all.
  static String closedField(int major) =>
      usesStateField(major) ? 'state' : 'is_closed';

  /// What to write to [closedField] to close a task.
  ///
  /// `CLOSED_STATES` in Odoo's own `project_task.py` is the same on 17, 18
  /// and 19: `1_done` ("Done") and `1_canceled`. Reopening puts the task
  /// back to the model's default, `01_in_progress`.
  static Object doneValue(int major) => usesStateField(major) ? '1_done' : true;

  /// What to write to [closedField] to reopen a task.
  static Object reopenValue(int major) =>
      usesStateField(major) ? '01_in_progress' : false;

  /// Whether the value read back from [closedField] means "finished".
  ///
  /// Reads both shapes, so one model field covers every version: the
  /// selection string on 17+, the boolean on older servers.
  static bool isClosedValue(Object? value) {
    if (value is bool) return value;
    if (value is String) return const {'1_done', '1_canceled'}.contains(value);
    return false;
  }

  /// The values `project.task.priority` accepts on this server.
  ///
  /// * up to 18 — `[('0', 'Low'), ('1', 'High')]`
  /// * 19 and later —
  ///   `[('0', 'Low'), ('1', 'Medium'), ('2', 'High'), ('3', 'Urgent')]`
  ///
  /// Empty only while the version is not known yet, which every caller reads
  /// as "show nothing rather than guess".
  static List<String> priorityValues(int major) {
    if (major <= 0) return const [];
    if (major >= 19) return const ['0', '1', '2', '3'];
    return const ['0', '1'];
  }

  /// How many stars to draw for this server's priority scale.
  ///
  /// One per value above "Low": a two-value server is a single star that is
  /// either lit or not, a four-value server is three.
  static int priorityStars(int major) {
    final values = priorityValues(major);
    return values.isEmpty ? 0 : values.length - 1;
  }

  /// The value to send for `project.task.priority`, or null when the
  /// version is unknown and there is nothing safe to write.
  ///
  /// [selectedIndex] is how many stars are lit, which maps straight onto
  /// the selection because Odoo numbers these values from '0' upwards with
  /// no gaps.
  static String? priorityValue({
    required int major,
    required int selectedIndex,
  }) {
    final values = priorityValues(major);
    if (values.isEmpty) return null;
    return values[selectedIndex.clamp(0, values.length - 1)];
  }

  /// Odoo's own label for each [priorityValues] value on this release.
  ///
  /// The labels are Odoo's own, which differ by release: a two-value server
  /// calls '1' "High", a four-value one calls it "Medium" and keeps "High"
  /// for '2'. Reading '1' as "High" on 19 — or as "Medium" on 16–18 — would
  /// name the same tasks differently from the server they came from.
  static Map<String, String> priorityLabels(int major) {
    final values = priorityValues(major);
    if (values.isEmpty) return const {};
    if (values.length > 2) {
      return const {'3': 'Urgent', '2': 'High', '1': 'Medium', '0': 'Low'};
    }
    return const {'1': 'High', '0': 'Low'};
  }
}
