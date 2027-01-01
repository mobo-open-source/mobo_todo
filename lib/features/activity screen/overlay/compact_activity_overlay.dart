import 'package:flutter/material.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:mobo_todo/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_todo/core/utils/color_constants.dart';
import 'package:mobo_todo/features/activity%20screen/model/activity_model.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/service/activity_icon.dart';
import 'package:mobo_todo/features/activity%20screen/service/add_activitiy.dart';
import 'package:mobo_todo/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_todo/shared/widgets/dialogs/loading_dialog.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_dialog_actions.dart';

import 'package:provider/provider.dart';

/// Dialog that lists a record's activities.
class CompactActivityOverlay extends StatefulWidget {
  final int resId;
  final String resModel;
  final String recordName;
  final VoidCallback? onActivityChanged;

  const CompactActivityOverlay({
    super.key,
    required this.resId,
    required this.resModel,
    required this.recordName,
    this.onActivityChanged,
  });

  @override
  State<CompactActivityOverlay> createState() => _CompactActivityOverlayState();
}

class _CompactActivityOverlayState extends State<CompactActivityOverlay> {
  bool _initialized = false;

  /// True while Mark as Done / Delete runs: the Activities dialog is hidden
  /// (kept mounted, so it is exactly as it was if the request fails) and only
  /// the loading dialog shows.
  bool _hidden = false;

  /// The activities deleted from this dialog, dropped from the provider's
  /// list once it has gone — see [OldAcitivityProvider.forgetActivity].
  final List<int> _deletedIds = [];
  OldAcitivityProvider? _provider;

  @override
  void dispose() {
    final provider = _provider;
    final ids = List<int>.of(_deletedIds);
    if (provider != null && ids.isNotEmpty) {
      // After the frame: a provider must not notify while the tree is being
      // torn down.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final id in ids) {
          provider.forgetActivity(id);
        }
      });
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) async {
      _fetchActivities();
    });
  }

  Future<void> _fetchActivities() async {
    final _activityProvider = Provider.of<OldAcitivityProvider>(
      context,
      listen: false,
    );
    await _activityProvider.fetchActivities(
      resId: widget.resId,
      resModel: widget.resModel,
    );
  }

  Future<void> _markActivityDone(ActivityModel activity) async {
    final _activityProvider = Provider.of<OldAcitivityProvider>(
      context,
      listen: false,
    );
    // Held for the whole request, as Delete's is, so nothing underneath can
    // be tapped and a second request cannot be sent.
    final navigator = Navigator.of(context);
    setState(() => _hidden = true);
    LoadingDialog.show(context, message: 'Marking as done...');

    final success = await _activityProvider.markActivityDone(
      activityId: activity.id,
      resId: widget.resId,
      resModel: widget.resModel,
      // So the Activity tab and the task list see this too, not just the
      // overlay it was done from.
      context: context,
    );

    // The loading dialog goes either way.
    if (mounted) navigator.pop();
    // On success the dialog is about to close, so it stays hidden.
    if (mounted && !success) setState(() => _hidden = false);

    if (success) {
      // Call the parent callback to refresh kanban view
      widget.onActivityChanged?.call();

      if (mounted) {
        CustomSnackbar.showSuccess(
          context,
          "Activity Marked as done successfully",
        );

        // Close the overlay after successful completion
        // This allows the user to click the activity icon again to see updated state
        Navigator.of(context).pop();
      }
    } else if (_activityProvider.error != null) {
      if (mounted) {
        CustomSnackbar.showError(context, "Activity Marked as done failed");
      }
    }
  }

  Future<void> _deleteActivity(ActivityModel activity) async {
    final _activityProvider = Provider.of<OldAcitivityProvider>(
      context,
      listen: false,
    );

    // Held for the whole request, over the Activities dialog, so there is
    // visible progress and nothing underneath can be tapped.
    final navigator = Navigator.of(context);
    setState(() => _hidden = true);
    LoadingDialog.show(context, message: 'Deleting activity...');

    final success = await _activityProvider.deleteActivity(
      activityId: activity.id,
      resId: widget.resId,
      resModel: widget.resModel,
      // So the Activity tab and the task list see this too, not just the
      // overlay it was done from.
      context: context,
    );

    // The loading dialog goes either way.
    if (mounted) navigator.pop();
    // On success the dialog is about to close, so it stays hidden.
    if (mounted && !success) setState(() => _hidden = false);

    if (success) {
      _provider = _activityProvider;
      _deletedIds.add(activity.id);

      // Call the parent callback to refresh kanban view
      widget.onActivityChanged?.call();

      if (mounted) {
        CustomSnackbar.showSuccess(context, "Activity deleted successfully");
        // Close the overlay after successful deletion
        // This allows the user to click the activity icon again to see updated state
        Navigator.of(context).pop();
      }
    } else if (_activityProvider.error != null) {
      if (mounted) {
        CustomSnackbar.showError(context, "Activity deleted failed");
      }
    }
  }

  void _showCreateActivityDialog() {
    showDialog(
      barrierColor: Colors.transparent,
      context: context,
      builder: (context) => AddActivityDialog(
        resId: widget.resId,
        model: widget.resModel,
        onSuccess: () {
          _fetchActivities();
          widget.onActivityChanged?.call();
        },
      ),
    );
  }

  /// Asks before deleting, through the shared confirmation dialog so it reads
  /// like every other one in the app.
  Future<void> _confirmDelete(ActivityModel activity) async {
    final confirmed = await CommonDialog.confirm(
      context,
      title: 'Delete Activity',
      message:
          'Are you sure you want to delete this activity? This action cannot be undone.',
      confirmText: 'Delete',
      icon: HugeIcons.strokeRoundedAlert02,
      topIconCentered: true,
      iconColor: AppTheme.primaryColor,
    );
    if (confirmed != true || !mounted) return;
    await _deleteActivity(activity);
  }

  /// Fallback for an activity the server sent no `state` for. Compares whole
  /// days: a deadline is a date, which parses to midnight, so comparing it
  /// with the current *time* called every activity due today overdue.
  String _getActivityState(ActivityModel activity) {
    final deadline = DateTime.tryParse(activity.dateDeadline);
    if (deadline == null) return 'planned';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(deadline.year, deadline.month, deadline.day);
    final days = due.difference(today).inDays;

    if (days < 0) return 'overdue';
    if (days == 0) return 'today';
    if (days == 1) return 'tomorrow';
    return 'planned';
  }

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;

    return Visibility(
      visible: !_hidden,
      maintainState: true,
      child: Consumer<OldAcitivityProvider>(
        builder: (context, provider, child) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(16),
            child: Container(
              width: MediaQuery.of(context).size.width * 0.9,
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.7,
                maxWidth: 400,
              ),
              decoration: BoxDecoration(
                color: isDarkTheme
                    ? ColorConstants.Grey800
                    : ColorConstants.mainWhite,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header
                  Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDarkTheme
                          ? ColorConstants.Grey800
                          : ColorConstants.mainWhite,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Activities',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: isDarkTheme
                                      ? ColorConstants.mainWhite
                                      : ColorConstants.mainBlack,
                                ),
                              ),
                              Text(
                                widget.recordName,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (provider.activities.isNotEmpty)
                          IconButton(
                            onPressed: provider.isCreating
                                ? null
                                : _showCreateActivityDialog,
                            icon: provider.isCreating
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : HugeIcon(
                                    icon: HugeIcons.strokeRoundedAdd01,
                                    size: 18,
                                    color: isDarkTheme
                                        ? ColorConstants.mainWhite
                                        : Theme.of(context).primaryColor,
                                  ),
                            style: IconButton.styleFrom(
                              // A light grey disc, so the button still reads as
                              // one on the plain header — it was white on white.
                              backgroundColor: isDarkTheme
                                  ? Colors.grey[800]
                                  : AppTheme.inputFill,
                              foregroundColor: Theme.of(context).primaryColor,
                              padding: const EdgeInsets.all(6),
                              minimumSize: const Size(32, 32),
                            ),
                          ),
                        SizedBox(width: 4),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: HugeIcon(
                            icon: HugeIcons.strokeRoundedCancel01,
                            size: 18,
                            color: isDarkTheme
                                ? ColorConstants.mainWhite
                                : ColorConstants.mainBlack,
                          ),
                          style: IconButton.styleFrom(
                            foregroundColor: Colors.grey[600],
                            padding: EdgeInsets.all(6),
                            minimumSize: Size(32, 32),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Activities List
                  Flexible(
                    child: provider.isLoading
                        ? Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CircularProgressIndicator(),
                                SizedBox(height: 16),
                                Text(
                                  'Loading activities...',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          )
                        : provider.activities.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                HugeIcon(
                                  icon: HugeIcons.strokeRoundedCalendar03,
                                  size: 48,
                                  color: Colors.grey[400],
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'No activities found',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey[600],
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Create your first activity',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[500],
                                  ),
                                ),
                                const SizedBox(height: 16),

                                ElevatedButton.icon(
                                  onPressed: provider.isCreating
                                      ? null
                                      : _showCreateActivityDialog,
                                  icon: const HugeIcon(
                                    icon: HugeIcons.strokeRoundedAdd01,
                                    size: 17,
                                  ),
                                  label: const Text('Create Activity'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Theme.of(
                                      context,
                                    ).primaryColor,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    elevation: 0,
                                    textStyle: const TextStyle(fontSize: 15),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            itemCount: provider.activities.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final activity = provider.activities[index];
                              return _ActivityCard(
                                activity: activity,
                                // The server's own state, as the Activity tab
                                // uses; the local date maths is only a fallback.
                                state: activity.state.isNotEmpty
                                    ? activity.state
                                    : _getActivityState(activity),
                                isDark: isDarkTheme,
                                onMarkDone: () => _markActivityDone(activity),
                                onDelete: () => _confirmDelete(activity),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One activity in the dialog.
///
/// The type leads, with its state as a pill carrying the type's icon; the
/// assignee and due date follow, and Delete / Mark as Done sit on the card
/// itself — the same card the events app's activity dialog uses — instead of
/// as two bare icons beside the title. The activity's summary and note stay,
/// since unlike an event's a task's activities usually carry them.
class _ActivityCard extends StatelessWidget {
  final ActivityModel activity;
  final String state;
  final bool isDark;

  final VoidCallback onMarkDone;
  final VoidCallback onDelete;

  const _ActivityCard({
    required this.activity,
    required this.state,
    required this.isDark,
    required this.onMarkDone,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final typeName = activity.activityTypeId.length > 1
        ? (activity.activityTypeId[1]?.toString() ?? 'Activity')
        : 'Activity';
    final assigneeName = activity.userId.length > 1
        ? (activity.userId[1]?.toString() ?? 'Unassigned')
        : 'Unassigned';
    // Odoo sends `false` for an empty summary, which the model can leave as
    // text.
    final summary = activity.summary.trim();
    final hasSummary =
        summary.isNotEmpty && summary != 'false' && summary != 'null';
    final due = DateTime.tryParse(activity.dateDeadline);
    final secondary = isDark ? Colors.grey.shade400 : ColorConstants.mainGrey;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(isDark),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white12 : Colors.grey.shade200,
          width: 0.5,
        ),
        boxShadow: const [AppShadows.cardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  typeName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimaryOn(isDark),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ActivityIcon(
                activityType: typeName,
                activityState: state,
                isLabel: true,
                size: 14,
              ),
            ],
          ),
          if (hasSummary) ...[
            const SizedBox(height: 4),
            Text(
              summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textPrimaryOn(isDark),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            assigneeName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: secondary),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              HugeIcon(
                icon: HugeIcons.strokeRoundedCalendar03,
                size: 14,
                color: secondary,
              ),
              const SizedBox(width: 6),
              Text(
                due == null ? '—' : DateFormat('dd MMM yyyy').format(due),
                style: TextStyle(fontSize: 13, color: secondary),
              ),
            ],
          ),
          if (activity.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Html(
              data: activity.note,
              style: {
                "body": Style(
                  margin: Margins.zero,
                  padding: HtmlPaddings.zero,
                  fontSize: FontSize(12),
                  color: secondary,
                ),
              },
            ),
          ],
          const SizedBox(height: 14),
          MoboDialogActions(
            cancelLabel: 'Delete',
            confirmLabel: 'Mark as Done',
            onCancel: onDelete,
            onConfirm: onMarkDone,
          ),
        ],
      ),
    );
  }
}

/// Opens the compact activity overlay for a record.
class CompactActivityOverlayHelper {
  static void showActivityOverlay({
    required BuildContext context,
    required int resId,
    required String resModel,
    required String recordName,
    VoidCallback? onActivityChanged,
  }) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => CompactActivityOverlay(
        resId: resId,
        resModel: resModel,
        recordName: recordName,
        onActivityChanged: onActivityChanged,
      ),
    );
  }
}
