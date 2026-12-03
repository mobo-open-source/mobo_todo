import 'odoo_version.dart';

/// Version-dependent field names and write rules for Odoo 16 / 17 / 18 / 19 / 20.
///
/// Each member records the release that changed it, so supporting a new
/// version means reviewing these rather than hunting through call sites.
class OdooCompat {
  /// Major version this instance describes, e.g. `16`.
  final int major;

  const OdooCompat(this.major);

  /// Compat table for the currently connected server.
  ///
  /// Holds no cache: [OdooVersion.major] reads the live session every call, so
  /// switching or adding an account is picked up immediately.
  static Future<OdooCompat> current() async =>
      OdooCompat(await OdooVersion.major());

  /// Odoo 19 removed `mobile` from `res.partner`, merging it into `phone`.
  bool get hasMobileField => major < 19;

  /// Whether `phone` can be written on the user's own `res.users` record.
  ///
  /// `res.users.write` bypasses access rights only when every key of the write
  /// is in `SELF_WRITEABLE_FIELDS`. Odoo 19 added `phone` to that list — its
  /// Preferences form edits `phone` on `res.users` — while 16/17/18 must write
  /// the number on `res.partner`, which needs `base.group_partner_manager`.
  bool get userPhoneIsSelfWritable => major >= 19;

  /// Fields a user may write on their own `res.users` record on this release.
  ///
  /// Anything outside this set has to be written on `res.partner`, where
  /// `base.group_user` grants read only — see [userPhoneIsSelfWritable].
  Set<String> get userSelfWritableFields => {
    'signature',
    'action_id',
    'company_id',
    'email',
    'name',
    'image_1920',
    'lang',
    'tz',
    if (userPhoneIsSelfWritable) 'phone',
  };

  /// True when the server is outside the range this app was built against.
  /// Calls still go through using the nearest supported behaviour.
  bool get isUntested =>
      major < OdooVersion.minSupported || major > OdooVersion.maxSupported;

  @override
  String toString() => 'OdooCompat(major: $major)';
}
