import 'package:flutter/material.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/shared/widgets/dialogs/loading_dialog.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_date_picker.dart';
import 'package:mobo_todo/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_form_footer.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_multi_select_field.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_form_field.dart';
import 'package:intl/intl.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_todo/features/activity%20screen/model/activity_model.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:provider/provider.dart';

/// Dialog for scheduling an activity.
class AddActivityDialog extends StatefulWidget {
  final int resId;
  final String model;
  final void Function()? onSuccess;
  const AddActivityDialog({
    super.key,
    required this.resId,
    required this.model,
    this.onSuccess,
  });

  @override
  State<AddActivityDialog> createState() => _AddActivityDialogState();
}

class _AddActivityDialogState extends State<AddActivityDialog> {
  bool validateActivityForm(ActivityProvider provider) {
    bool isValid = true;

    setState(() {
      activityTypeError = null;
      assigneeError = null;
      dateError = null;

      if (provider.selecteActivity == null) {
        activityTypeError = "Please select activity type";
        isValid = false;
      }

      if (provider.selectUser == null) {
        assigneeError = "Please select assignee";
        isValid = false;
      }

      if (activityDateController.text.isEmpty) {
        dateError = "Please select date";
        isValid = false;
      }
    });

    return isValid;
  }

  /// True while a create is running. Only a re-entry guard: the form itself
  /// is left exactly as the user filled it in, and the blocking
  /// [LoadingDialog] above it is what shows that work is happening.
  bool _isCreating = false;

  /// Why the last create failed, shown above the footer. Inline because a
  /// snackbar is hosted by the Scaffold under this dialog and would render
  /// behind it.
  String? _createError;

  String? activityTypeError;
  String? assigneeError;
  String? dateError;
  String? selectedDate;
  ActivityType? selectedActivity;
  TextEditingController titleController = TextEditingController();
  TextEditingController desccontroller = TextEditingController();
  TextEditingController deadlinecontroller = TextEditingController();
  TextEditingController searchController = TextEditingController();
  TextEditingController summaryController = TextEditingController();
  TextEditingController noteController = TextEditingController();
  TextEditingController activityDateController = TextEditingController();
  TextEditingController activitySearchController = TextEditingController();
  TextEditingController assigneesSearchController = TextEditingController();

  FocusNode summaryNode = FocusNode();
  FocusNode noteNode = FocusNode();

  bool showDropdown = false;
  int selectedActivityType = 0;
  int selectedIndex = 0;
  int SelectedtagIndex = 0;
  final formkey = GlobalKey<FormState>();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      context.read<ActivityProvider>().fecthActivityType();
      context.read<ActivityProvider>().fethcActivityUsers();
      // Redraws the field's focused outline. Guarded because a focus
      // change can still arrive while the form is being torn down, and
      // setState after dispose throws.
      summaryNode.addListener(_onFocusChanged);
      noteNode.addListener(_onFocusChanged);
    });
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    summaryController.dispose();
    noteController.dispose();
    // Were never released: their listeners called setState on a form that
    // had already gone.
    summaryNode.removeListener(_onFocusChanged);
    noteNode.removeListener(_onFocusChanged);
    summaryNode.dispose();
    noteNode.dispose();
    super.dispose();
  }

  bool get isMeeting => selectedActivity?.name.toLowerCase() == 'meeting';

  /// True once every required field — activity type, assignee and date —
  /// is filled in, driving the confirm button's enabled state rather than
  /// leaving it always tappable and relying on the after-the-fact validator.
  bool _isFormFilled(ActivityProvider provider) =>
      provider.selecteActivity != null &&
      provider.selectUser != null &&
      activityDateController.text.isNotEmpty;

  /// Creates the activity behind a blocking loading dialog.
  ///
  /// Nothing in the form changes while this runs: the fields are not cleared
  /// and the buttons keep their labels. On success the loading dialog and the
  /// form close together; on failure only the loading dialog closes, so what
  /// the user typed is still there to retry with.
  Future<void> _create(
    ActivityProvider activityProvider,
    OldAcitivityProvider oldprovider,
  ) async {
    if (_isCreating || !validateActivityForm(activityProvider)) return;

    final taskProvider = context.read<TaskProvider>();
    final navigator = Navigator.of(context);
    // The Navigator's own context outlives this dialog, so the success
    // snackbar can still be raised once the form has gone.
    final hostContext = navigator.context;

    _isCreating = true;
    _createError = null;
    LoadingDialog.show(context, message: 'Creating activity...');

    bool created = false;
    try {
      created = await oldprovider.createActivity(
        context: context,
        resId: widget.resId,
        activityTypeId: activityProvider.selecteActivity!.id,
        userId: activityProvider.selectUser!.id,
        summary: summaryController.text,
        dateDeadline: activityDateController.text,
        resModel: 'project.task',
        note: noteController.text,
      );
      if (created) {
        await oldprovider.fetchActivities(
          resId: widget.resId,
          resModel: 'project.task',
        );
        await taskProvider.fetchTasks();
      }
    } catch (_) {
      created = false;
    }

    _isCreating = false;
    if (!mounted) return;

    // The loading dialog is the topmost route, so it closes first.
    if (navigator.canPop()) navigator.pop();

    if (!created) {
      setState(
        () => _createError = 'Could not create the activity. Please try again.',
      );
      return;
    }

    navigator.pop();
    // Plain assignments, not the notifying setters: the form is still
    // fading out at this point, and a rebuild now would show it emptied.
    activityProvider.selectUser = null;
    activityProvider.selecteActivity = null;
    CustomSnackbar.showSuccess(hostContext, 'Activity created successfully');
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final screenWidth = mediaQuery.size.width;
    return Dialog(
      backgroundColor: surfaces.dialog,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Consumer2<ActivityProvider, OldAcitivityProvider>(
        builder: (context, activityProvider, oldprovider, child) {
          return SingleChildScrollView(
            child: Form(
              key: formkey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 5, vertical: 15),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(20),
                        topRight: Radius.circular(20),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Text(
                            "Add Activity",
                            style: TextStyle(
                              color: surfaces.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 20,
                            ),
                          ),
                          Spacer(),
                          InkWell(
                            onTap: () {
                              Navigator.pop(context);
                              activityProvider.clearSelectedActivity(
                                activitySearchController,
                              );
                            },
                            child: HugeIcon(
                              icon: HugeIcons.strokeRoundedCancel01,
                              color: surfaces.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // §6/§7 — every field is label + filled input, with
                        // the required marker on the label and the message
                        // beneath. The activity type and assignee are Odoo
                        // many2one fields, so they use the single-select
                        // picker rather than the multi-select one.
                        MoboSingleSelectField<int>(
                          label: "Activity Type",
                          isRequired: true,
                          hintText: "Select Activity Type",
                          panelTitle: "Select Activity Type",
                          errorText: activityTypeError,
                          options: [
                            for (final type in activityProvider.activityType)
                              MoboSelectOption<int>(
                                value: type.id,
                                label: type.name,
                              ),
                          ],
                          selected: activityProvider.selecteActivity?.id,
                          onChanged: (id) {
                            // Passed through even when null: that is the
                            // clear button, and dropping it here is what made
                            // the x do nothing.
                            activityProvider.onSelectedtype(
                              id == null
                                  ? null
                                  : activityProvider.activityType
                                        .where((t) => t.id == id)
                                        .firstOrNull,
                            );
                            setState(() => activityTypeError = null);
                          },
                        ),
                        SizedBox(height: screenHeight * 0.020),

                        MoboTextField(
                          label: "Summary",
                          hintText: "Enter summary",
                          controller: summaryController,
                          focusNode: summaryNode,
                        ),
                        SizedBox(height: screenHeight * 0.020),

                        MoboSingleSelectField<int>(
                          label: "Assigned To",
                          isRequired: true,
                          hintText: "Select assignee",
                          panelTitle: "Select Assignee",
                          errorText: assigneeError,
                          options: [
                            for (final user in activityProvider.activityUser)
                              MoboSelectOption<int>(
                                value: user.id,
                                label: user.name,
                              ),
                          ],
                          selected: activityProvider.selectUser?.id,
                          onChanged: (id) {
                            activityProvider.onSelecteeUser(
                              id == null
                                  ? null
                                  : activityProvider.activityUser
                                        .where((u) => u.id == id)
                                        .firstOrNull,
                            );
                            setState(() => assigneeError = null);
                          },
                        ),
                        SizedBox(height: screenHeight * 0.020),

                        MoboTextField(
                          label: "Internal Note",
                          hintText: "Enter Internal Note",
                          controller: noteController,
                          focusNode: noteNode,
                          minLines: 3,
                          maxLines: 5,
                        ),
                        SizedBox(height: screenHeight * 0.020),

                        MoboTextField(
                          label: "Date",
                          isRequired: true,
                          hintText: "Select date",
                          controller: activityDateController,
                          readOnly: true,
                          prefixIcon: Padding(
                            padding: const EdgeInsets.only(left: 12, right: 8),
                            child: HugeIcon(
                              icon: HugeIcons.strokeRoundedCalendar03,
                              size: 18,
                              color: Colors.grey.shade500,
                            ),
                          ),
                          validator: (_) => dateError,
                          onTap: () async {
                            final pickedDate = await showMoboDatePicker(
                              context: context,
                            );
                            if (pickedDate != null) {
                              setState(() {
                                activityDateController.text = DateFormat(
                                  'yyyy-MM-dd',
                                ).format(pickedDate);
                                dateError = null;
                              });
                            }
                          },
                        ),
                        SizedBox(height: screenHeight * 0.030),
                        if (_createError != null) ...[
                          Text(
                            _createError!,
                            style: TextStyle(
                              color: surfaces.danger,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        // §5 — the two-button footer. It is deliberately not
                        // given an `isSubmitting` state: while the create
                        // runs a blocking loading dialog sits above the whole
                        // form, so the form underneath stays exactly as the
                        // user left it instead of changing label mid-request.
                        MoboFormFooter(
                          useSafeArea: false,
                          horizontalPadding: 0,
                          cancelLabel: "Discard",
                          confirmLabel: "Create",
                          onCancel: () => Navigator.of(context).pop(),
                          onConfirm: !_isFormFilled(activityProvider)
                              ? null
                              : () => _create(activityProvider, oldprovider),
                        ),
                        SizedBox(height: screenHeight * 0.010),
                      ],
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
