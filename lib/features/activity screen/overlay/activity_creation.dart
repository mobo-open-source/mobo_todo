import 'package:flutter/material.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_todo/features/activity%20screen/overlay/compact_activity_overlay.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/service/activity_icon.dart';
import 'package:mobo_todo/features/activity%20screen/service/activity_utils.dart';

import 'package:provider/provider.dart';

/// Activity icon of a record, with its count, that opens the activity list.
class EnhancedActivityIcon extends StatefulWidget {
  final bool isDarkmode;
  final int resId;
  final String resModel;
  final String recordName;
  final String? activityType;
  final String? activityState;
  final bool showBadge;
  final double size;
  final double radius;
  final VoidCallback? onActivityChanged;

  const EnhancedActivityIcon({
    super.key,
    required this.resId,
    required this.resModel,
    required this.recordName,
    this.activityType,
    this.activityState,
    this.showBadge = true,
    this.size = 17,
    this.radius = 14,
    this.onActivityChanged,
    required this.isDarkmode,
  });

  @override
  State<EnhancedActivityIcon> createState() => _EnhancedActivityIconState();
}

class _EnhancedActivityIconState extends State<EnhancedActivityIcon> {
  Map<String, int>? _activityCount;
  bool _isLoading = false;

  /// The cache revision this badge's count was read at.
  ///
  /// The count is otherwise read once and then only when the user changes
  /// something through this badge's own overlay, so an activity completed
  /// or cancelled from the Activity tab left the badge showing a count that
  /// was no longer true. The provider bumps its revision whenever it drops
  /// a cached count; when that no longer matches, this reloads.
  int? _countRevision;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((timeStamp) async {
      if (widget.showBadge) {
        _loadActivityCount();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.showBadge) return;

    final revision = context.watch<OldAcitivityProvider>().countRevision;
    if (_countRevision == null) {
      _countRevision = revision;
      return;
    }
    if (_countRevision == revision) return;

    _countRevision = revision;
    // Not during build: this fires while dependencies are being resolved.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadActivityCount());
  }

  Future<void> _loadActivityCount() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
    });
    try {
      final activityProvider = Provider.of<OldAcitivityProvider>(
        context,
        listen: false,
      );

      final count = await activityProvider.getActivityCount(
        resId: widget.resId,
        resModel: widget.resModel,
      );
      if (mounted) {
        setState(() {
          _activityCount = count;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showActivityOverlay() {
    CompactActivityOverlayHelper.showActivityOverlay(
      context: context,
      resId: widget.resId,
      resModel: widget.resModel,
      recordName: widget.recordName,
      onActivityChanged: () {
        // Call parent callback first
        widget.onActivityChanged?.call();
        // Force refresh activity count after changes
        if (widget.showBadge) {
          _loadActivityCount();
        }
        // Force rebuild of the widget to reflect changes
        if (mounted) {
          setState(() {
            // This will trigger a rebuild with updated activity count
          });
        }
      },
    );
  }

  Color _getBadgeColor() {
    if (_activityCount == null) return StatusColors.statusGrey;
    // §1 — one semantic map for every activity indicator in the app.
    return StatusColors.forActivityState(
      StatusColors.activityStateForCounts(
        overdue: _activityCount!['overdue'] ?? 0,
        today: _activityCount!['today'] ?? 0,
      ),
    );
  }

  String _getBadgeText() {
    if (_activityCount == null) return '';
    final total = _activityCount!['total'] ?? 0;
    if (total > 99) return '99+';
    return total.toString();
  }

  Widget _buildActivityIcon() {
    // If we have specific activity type and state, use the standard ActivityIcon
    if (widget.activityType != null && widget.activityState != null) {
      return ActivityIcon(
        activityType: widget.activityType,
        activityState: widget.activityState,
        size: widget.size,
        radius: widget.radius,
      );
    }
    // Otherwise, show a generic activity icon based on activity count.
    //
    // The state colour used to be computed into `iconColor` and then never
    // read: the circle was painted a flat grey and the glyph always black,
    // so a task with something overdue looked exactly like one with nothing
    // due. Rendered as a §16 tinted circle now — a wash of the state colour
    // behind a glyph in that same colour.
    final counts = _activityCount;
    final int total = counts?['total'] ?? 0;

    // textSecondary, not statusGrey: the latter is a mid grey that sinks into
    // the dark card, which left the "nothing scheduled" icon barely visible.
    final Color iconColor = total == 0
        ? context.surfaces.textSecondary
        : StatusColors.forActivityState(
            StatusColors.activityStateForCounts(
              overdue: counts?['overdue'] ?? 0,
              today: counts?['today'] ?? 0,
            ),
          );

    // An alarm clock only for the overdue case; everything else is a
    // calendar, as before.
    final bool isOverdue = (counts?['overdue'] ?? 0) > 0;

    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: iconColor.withValues(
        alpha: widget.isDarkmode ? 0.28 : 0.16,
      ),
      child: HugeIcon(
        icon: isOverdue
            ? HugeIcons.strokeRoundedAlarmClock
            : HugeIcons.strokeRoundedCalendar03,
        size: widget.size,
        color: iconColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _showActivityOverlay,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Main activity icon
          _isLoading
              ? SizedBox(
                  width: widget.radius * 2,
                  height: widget.radius * 2,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).primaryColor,
                  ),
                )
              : _buildActivityIcon(),
          // Badge for activity count
          if (widget.showBadge &&
              _activityCount != null &&
              (_activityCount!['total'] ?? 0) > 0 &&
              !_isLoading)
            Positioned(
              top: -2,
              right: -1,

              child: Container(
                padding: EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: _getBadgeColor(),
                  borderRadius: BorderRadius.circular(10),
                  // The ring separates the badge from whatever it overlaps, so
                  // it has to be the surface behind it — white on the dark
                  // card read as a bright outline.
                  border: Border.all(color: context.surfaces.card, width: 1),
                ),
                constraints: const BoxConstraints(minWidth: 18, minHeight: 10),
                child: Text(
                  _getBadgeText(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 7,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          // Priority indicator for overdue activities
          if (widget.showBadge &&
              _activityCount != null &&
              (_activityCount!['overdue'] ?? 0) > 0 &&
              !_isLoading)
            Positioned(
              bottom: -2,
              right: -2,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Activity indicator for a task tile, coloured by the activity state.
class ActivityIconCustom extends StatelessWidget {
  final bool isdarkmode;
  final Map<dynamic, dynamic> record;
  final VoidCallback? onActivityChanged;

  const ActivityIconCustom({
    super.key,
    required this.record,
    this.onActivityChanged,
    required this.isdarkmode,
  });
  @override
  Widget build(BuildContext context) {
    final activityInfo = ActivityUtils.extractActivityInfo(record);
    final recordId = ActivityUtils.getRecordId(record);
    final recordName = ActivityUtils.getRecordName(record);
    final recordModel = ActivityUtils.getRecordModel(record);
    // Determine activity state from deadline if not explicitly set
    String? activityState = activityInfo['state'];
    if (activityState == null && activityInfo['deadline'] != null) {
      activityState = ActivityUtils.determineActivityState(
        activityInfo['deadline'],
      );
    }
    return EnhancedActivityIcon(
      isDarkmode: isdarkmode,
      resId: recordId,
      resModel: recordModel,
      recordName: recordName,
      activityType: activityInfo['type'],
      activityState: activityState,
      showBadge: false,
      onActivityChanged: onActivityChanged,
    );
  }
}

/// Shows the activity count for the record [resId] of [resModel].
class ActivityCounter extends StatefulWidget {
  final int resId;
  final String resModel;
  final TextStyle? textStyle;
  final bool showIcon;

  const ActivityCounter({
    super.key,
    required this.resId,
    required this.resModel,
    this.textStyle,
    this.showIcon = true,
  });

  @override
  State<ActivityCounter> createState() => _ActivityCounterState();
}

class _ActivityCounterState extends State<ActivityCounter> {
  Map<String, int>? _activityCount;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadActivityCount();
  }

  Future<void> _loadActivityCount() async {
    if (!mounted) return;

    try {
      final activityProvider = Provider.of<OldAcitivityProvider>(
        context,
        listen: false,
      );
      final count = await activityProvider.getActivityCount(
        resId: widget.resId,
        resModel: widget.resModel,
      );
      if (mounted) {
        setState(() {
          _activityCount = count;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (_activityCount == null || (_activityCount!['total'] ?? 0) == 0) {
      return const SizedBox.shrink();
    }
    final total = _activityCount!['total'] ?? 0;
    final overdue = _activityCount!['overdue'] ?? 0;
    final today = _activityCount!['today'] ?? 0;

    final Color textColor = total == 0
        ? StatusColors.statusGrey
        : StatusColors.forActivityState(
            StatusColors.activityStateForCounts(overdue: overdue, today: today),
          );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showIcon) ...[
          HugeIcon(
            icon: HugeIcons.strokeRoundedCalendar03,
            size: 14,
            color: textColor,
          ),
          const SizedBox(width: 4),
        ],
        Text(
          total.toString(),
          style:
              widget.textStyle?.copyWith(color: textColor) ??
              TextStyle(
                fontSize: 12,
                color: textColor,
                fontWeight: FontWeight.w500,
              ),
        ),
      ],
    );
  }
}
