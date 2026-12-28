import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:mobo_todo/core/utils/odoo_datetime.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_date_picker.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_html_editor.dart';
import 'package:mobo_todo/features/addTask%20screen/model/tag_model.dart';
import 'package:mobo_todo/features/addTask%20screen/model/user_model.dart';
import 'package:mobo_todo/core/services/connectivity_status.dart';
import 'package:mobo_todo/shared/widgets/dialogs/confirm_discard_dialog.dart';
import 'package:mobo_todo/shared/widgets/errors/offline_gate.dart';
import 'package:mobo_todo/shared/widgets/dialogs/loading_dialog.dart';
import 'package:mobo_todo/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_form_footer.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_multi_select_field.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_form_field.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/personal_stage_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/tag_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/add_task_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_details_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/core/utils/color_constants.dart';
import 'package:provider/provider.dart';

/// Form for creating or editing a task.
class AddTaskScreen extends StatefulWidget {
  final List<dynamic>? tags;
  final int? id;
  final bool isEdit;
  final String? personalStagename;
  final int? personalStageid;
  final String? title;
  final String? description;
  final String? deadline;
  final String? assignees;
  final String? priority;

  const AddTaskScreen({
    super.key,
    required this.isEdit,
    this.title,
    this.deadline,
    this.assignees,
    this.description,
    this.id,
    this.tags,

    this.priority,
    this.personalStagename,
    this.personalStageid,
  });

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  /// Clears the form back to its empty state.
  ///
  /// Both footer buttons used to inline this, in two copies that had already
  /// drifted apart.
  void _resetForm(
    TaskProvider taskProvider,
    AddTaskProvider addTaskProvider,
    TagProvider tagProvider,
  ) {
    titleController.clear();
    deadlinecontroller.clear();
    _descriptionEditor.clear();
    searchController.clear();
    tagController.clear();
    _resetSelections(taskProvider, addTaskProvider, tagProvider);
  }

  /// The part of [_resetForm] that lives in the shared providers rather than
  /// in this form's own controllers — what has to be forgotten so the next
  /// Add Task opens empty.
  void _resetSelections(
    TaskProvider taskProvider,
    AddTaskProvider addTaskProvider,
    TagProvider tagProvider,
  ) {
    taskProvider.selectedIndex = -1;
    addTaskProvider.userList.clear();
    addTaskProvider.selectedUserItems.clear();
    addTaskProvider.isLoggedUserAutomaticallyAdded = false;
    tagProvider.selectedTagItems.clear();
  }

  /// True while a save is running. Only a re-entry guard: the form is not
  /// given a "submitting" state, because the blocking [LoadingDialog] above
  /// it is what shows that work is happening.
  bool _isSaving = false;

  /// Saves the task behind a blocking loading dialog.
  ///
  /// Nothing in the form changes while this runs — the fields keep their
  /// values and the footer button keeps its label. On success the loading
  /// dialog and the form close together; on failure only the loading dialog
  /// closes, so what the user typed is still there to retry with.
  Future<void> _save(
    TaskProvider taskProvider,
    AddTaskProvider addTaskProvider,
    TagProvider tagProvider,
  ) async {
    if (_isSaving || !formkey.currentState!.validate()) return;

    final priorityCount = taskProvider.selectedIndex + 1;
    final userIds = addTaskProvider.selectedUserItems.map((u) => u.id).toList();
    final tagIds = tagProvider.selectedTagItems.map((t) => t.id).toList();
    final deadline = deadlinecontroller.text.replaceAll(".000", "");

    final navigator = Navigator.of(context);
    // The Navigator's own context outlives this form, so the success
    // snackbar can still be raised once the form has gone.
    final hostContext = navigator.context;
    final route = ModalRoute.of(context);

    _isSaving = true;
    LoadingDialog.show(
      context,
      message: widget.isEdit ? 'Updating task...' : 'Adding task...',
    );

    bool saved = false;
    try {
      saved = widget.isEdit
          ? await addTaskProvider.updateTask(
              context,
              id: widget.id!,
              name: titleController.text,
              userId: userIds,
              deadline: deadline,
              description: _descriptionEditor.toHtml(),
              priority: priorityCount.toString(),
              tagId: tagIds,
            )
          : await addTaskProvider.addTask(
              context,
              name: titleController.text,
              userId: userIds,
              deadline: deadline,
              description: _descriptionEditor.toHtml(),
              priority: priorityCount,
              tagId: tagIds,
            );
    } catch (_) {
      saved = false;
    }

    _isSaving = false;
    if (!mounted) return;

    // The loading dialog is the topmost route, so it closes first.
    if (navigator.canPop()) navigator.pop();

    if (!saved) {
      CustomSnackbar.showError(
        context,
        widget.isEdit ? 'Task update failed' : 'Task could not be added',
      );
      return;
    }

    navigator.pop();
    CustomSnackbar.showSuccess(
      hostContext,
      widget.isEdit
          ? 'Task updated successfully'
          : 'New task added successfully',
    );
    // Forgotten only once the form has finished leaving: the shared
    // selections feed fields that are still fading out, and clearing them
    // now would show the form emptying as it closes. The form's own
    // controllers are not touched — they go with it.
    route?.completed.then(
      (_) => _resetSelections(taskProvider, addTaskProvider, tagProvider),
    );
  }

  late TextEditingController titleController = TextEditingController(
    text: widget.title,
  );
  /// Odoo's `description` is an HTML field; this editor works in real HTML
  /// end to end, so opening a task for edit keeps its headings/lists/bold
  /// formatting instead of flattening them to plain text.
  late final MoboHtmlEditorController _descriptionEditor =
      MoboHtmlEditorController(initialHtml: widget.description);
  late TextEditingController deadlinecontroller = TextEditingController(
    text: widget.deadline != null ? widget.deadline : "",
  );

  /// What the deadline field displays: the local rendering of
  /// [deadlinecontroller]'s UTC wire value. Kept separate so the value sent
  /// to Odoo is never the one formatted for reading.
  late TextEditingController _deadlineDisplayController = TextEditingController(
    text: OdooDateTime.display(widget.deadline),
  );

  late TextEditingController searchController = TextEditingController();
  late TextEditingController tagController = TextEditingController();
  final FocusNode titleNode = FocusNode(debugLabel: 'taskTitle');

  int selectedIndex = 0;
  int SelectedtagIndex = 0;
  final formkey = GlobalKey<FormState>();

  /// True while the screen's own data — users, tags, Odoo version and, when
  /// editing, personal stages — is still being fetched. The form isn't
  /// usable until all of that is in, so a skeleton is shown instead of
  /// fields that would otherwise render empty and pop in piecemeal.
  bool _initialLoading = true;

  /// The assignees/tags/priority this task opened with, captured once the
  /// edit data has loaded, so [_hasUnsavedChanges] has a baseline to diff
  /// the live form state against.
  Set<int> _initialUserIds = {};
  Set<int> _initialTagIds = {};
  int _initialPriorityIndex = -1;

  /// Redraws the footer so the confirm button reflects the form's current
  /// contents.
  void _onFormChanged() {
    if (mounted) setState(() {});
  }

  /// Whether editing this task has actually changed anything, comparing
  /// every field against what it opened with. Only meaningful when
  /// [AddTaskScreen.isEdit] is true.
  bool _hasUnsavedChanges(
    AddTaskProvider addtaskProvider,
    TagProvider tagProvider,
    TaskProvider taskProvider,
  ) {
    if (titleController.text != (widget.title ?? '')) return true;
    if (deadlinecontroller.text != (widget.deadline ?? '')) return true;
    if (_descriptionEditor.isDirty) return true;

    final currentUserIds = addtaskProvider.selectedUserItems
        .map((u) => u.id)
        .toSet();
    if (currentUserIds.length != _initialUserIds.length ||
        !currentUserIds.containsAll(_initialUserIds)) {
      return true;
    }

    final currentTagIds = tagProvider.selectedTagItems.map((t) => t.id).toSet();
    if (currentTagIds.length != _initialTagIds.length ||
        !currentTagIds.containsAll(_initialTagIds)) {
      return true;
    }

    return taskProvider.selectedIndex != _initialPriorityIndex;
  }

  /// Whether leaving now would lose input: any change when editing, or any
  /// entered content when adding.
  bool _isDirty() {
    final addTaskProvider = context.read<AddTaskProvider>();
    final tagProvider = context.read<TagProvider>();
    final taskProvider = context.read<TaskProvider>();
    if (widget.isEdit) {
      return _hasUnsavedChanges(addTaskProvider, tagProvider, taskProvider);
    }
    return titleController.text.trim().isNotEmpty ||
        deadlinecontroller.text.isNotEmpty ||
        _descriptionEditor.isDirty ||
        tagProvider.selectedTagItems.isNotEmpty;
  }

  /// Back button, system back and the footer's Discard all land here: asks
  /// before throwing away unsaved input, then clears the form and pops.
  Future<void> _leave() async {
    if (_isDirty()) {
      final discard = await ConfirmDiscardDialog.show(context);
      if (discard != true || !mounted) return;
    }
    final taskProvider = context.read<TaskProvider>();
    final addTaskProvider = context.read<AddTaskProvider>();
    final tagProvider = context.read<TagProvider>();
    _resetForm(taskProvider, addTaskProvider, tagProvider);
    Navigator.pop(context);
  }

  @override
  @override
  void initState() {
    super.initState();
    titleController.addListener(_onFormChanged);
    _descriptionEditor.quill.addListener(_onFormChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PersonalStageProvider>().initstage(widget.personalStageid);
      _loadFormData();
    });
  }

  /// Whether the edit baselines have been taken from the task being edited.
  /// They are taken once: a reload after the connection returns must not
  /// overwrite what the user has changed since.
  bool _baselinesApplied = false;

  /// Fetches what the form's pickers need and, when editing, seeds them from
  /// the task. Runs on open and again when the connection comes back after
  /// the offline view replaced the form.
  Future<void> _loadFormData() async {
    final addTaskProvider = Provider.of<AddTaskProvider>(
      context,
      listen: false,
    );
    final personalStageProvider = context.read<PersonalStageProvider>();
    final taskProvider = Provider.of<TaskProvider>(context, listen: false);
    final tagProvider = Provider.of<TagProvider>(context, listen: false);
    final taskDetailProvider = Provider.of<TaskDetailsProvider>(
      context,
      listen: false,
    );
    try {
      await Future.wait([
        addTaskProvider.fethcUsers(),
        // This form's shape depends on the server version, so read it up
        // front rather than waiting on the task fetch to set it.
        taskProvider.loadOdooVersion(),
        taskProvider.fetchTasks(),
        tagProvider.fetchTags(),
        personalStageProvider.PersonalStages(),
      ]);
    } catch (_) {
      // Left on the loading skeleton. When the cause is the network the
      // offline view is already up (the request layer reported it) and
      // reloads this on reconnect; anything else keeps the skeleton rather
      // than showing pickers that have nothing to pick from.
      return;
    }
    if (!mounted) return;
    if (!_baselinesApplied) {
      _baselinesApplied = true;
      if (widget.isEdit && widget.tags != null) {
        final allTags = taskDetailProvider.allTags;
        final allUser = taskDetailProvider.allUSers;
        final selectedTags = allTags
            .where((tag) => widget.tags!.contains(tag.id))
            .toList();
        final selectedUsers = allUser
            .where((element) => widget.assignees!.contains(element.name))
            .toList();
        addTaskProvider.selectedUserItems = selectedUsers;
        tagProvider.selectedTagItems = selectedTags;
        _initialUserIds = selectedUsers.map((u) => u.id).toSet();
        _initialTagIds = selectedTags.map((t) => t.id).toSet();
        tagProvider.notifyListeners();
      }
      if (widget.isEdit && widget.priority != null) {
        int parsedPriority = int.tryParse(widget.priority!) ?? 0;
        taskProvider.selectedIndex = parsedPriority - 1;
        _initialPriorityIndex = parsedPriority - 1;
      }
    }
    setState(() => _initialLoading = false);
  }

  @override
  void dispose() {
    // These lines read `searchController;` before — an expression statement
    // that evaluates the field and discards it, so nothing was ever
    // released.
    titleController.removeListener(_onFormChanged);
    titleController.dispose();
    deadlinecontroller.dispose();
    _deadlineDisplayController.dispose();
    searchController.dispose();
    tagController.dispose();
    titleNode.dispose();
    _descriptionEditor.quill.removeListener(_onFormChanged);
    _descriptionEditor.dispose();
    super.dispose();
  }

  /// A label-sized bar over a filled bar, standing in for one §6 form field
  /// (label + input) while its options are still loading.
  Widget _fieldSkeleton(Color placeholder, {double labelWidth = 90}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: labelWidth,
          height: 12,
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: placeholder,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        Container(
          width: double.infinity,
          height: 48,
          decoration: BoxDecoration(
            color: placeholder,
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ],
    );
  }

  /// Stands in for the whole "Task Details" card while users, tags, the
  /// Odoo version and (when editing) personal stages are still being
  /// fetched, mirroring the real form's field order so the skeleton doesn't
  /// jump around once the data lands and the real card replaces it.
  Widget _buildFormShimmer(bool isDarkTheme) {
    final shimmerBase = isDarkTheme ? Colors.grey[800]! : Colors.grey[300]!;
    final shimmerHighlight = isDarkTheme
        ? Colors.grey[700]!
        : Colors.grey[100]!;
    final placeholder = isDarkTheme ? Colors.grey[700]! : Colors.grey[200]!;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          if (!isDarkTheme)
            BoxShadow(
              color: Colors.grey.shade300,
              blurRadius: 10,
              offset: const Offset(0, 1),
            ),
        ],
        color: isDarkTheme ? ColorConstants.Grey800 : ColorConstants.mainWhite,
      ),
      padding: const EdgeInsets.all(15),
      child: Shimmer.fromColors(
        baseColor: shimmerBase,
        highlightColor: shimmerHighlight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 120,
              height: 16,
              decoration: BoxDecoration(
                color: placeholder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 20),
            _fieldSkeleton(placeholder, labelWidth: 80), // Task title
            const SizedBox(height: 20),
            if (widget.isEdit) ...[
              _fieldSkeleton(placeholder, labelWidth: 50), // Stage
              const SizedBox(height: 20),
            ],
            _fieldSkeleton(placeholder, labelWidth: 80), // Assignees
            const SizedBox(height: 20),
            _fieldSkeleton(placeholder, labelWidth: 70), // Deadline
            const SizedBox(height: 20),
            _fieldSkeleton(placeholder, labelWidth: 50), // Tags
            const SizedBox(height: 20),
            Container(
              width: 140,
              height: 12,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: placeholder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Container(
              width: double.infinity,
              height: 180,
              decoration: BoxDecoration(
                color: placeholder,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 70,
                  height: 16,
                  decoration: BoxDecoration(
                    color: placeholder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(
                    3,
                    (index) => Padding(
                      padding: const EdgeInsets.all(2),
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: placeholder,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Stands in for the footer's confirm button while the screen's own data
  /// is still loading — the button itself is disabled during that window
  /// (see [_buildFormShimmer]'s comment on [_initialLoading]), but it still
  /// rendered as a real, solid button; this keeps the loading state visibly
  /// consistent all the way to the bottom of the screen instead of stopping
  /// at the form card.
  Widget _buildFooterShimmer(bool isDarkTheme) {
    final shimmerBase = isDarkTheme ? Colors.grey[800]! : Colors.grey[300]!;
    final shimmerHighlight = isDarkTheme
        ? Colors.grey[700]!
        : Colors.grey[100]!;
    final placeholder = isDarkTheme ? Colors.grey[700]! : Colors.grey[200]!;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Shimmer.fromColors(
          baseColor: shimmerBase,
          highlightColor: shimmerHighlight,
          child: Container(
            height: 48,
            width: double.infinity,
            decoration: BoxDecoration(
              color: placeholder,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final taskProvider = Provider.of<TaskProvider>(context);
    final tagProvider = Provider.of<TagProvider>(context);
    final addTaskProvider = Provider.of<AddTaskProvider>(context);
    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: isDarkTheme
              ? ColorConstants.grey900
              : ColorConstants.backgroundWhite,
          title: Text(
            widget.isEdit ? "Edit task" : "Add Task",
            style: AppTheme.pageTitleStyle(context),
          ),
          leading: IconButton(
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              color: isDarkTheme
                  ? ColorConstants.mainWhite
                  : ColorConstants.mainBlack,
            ),
            onPressed: () => _leave(),
          ),
        ),
        // While the server cannot be reached the form is replaced by the
        // offline view. What the user has typed is held by this State (the
        // controllers and the description editor), so it is all still here
        // when the form comes back.
        body: OfflineGate(
          onReconnect: _loadFormData,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
              child: _initialLoading
                  ? _buildFormShimmer(isDarkTheme)
                  : Consumer<AddTaskProvider>(
                      builder: (context, addtaskProvider, child) {
                        final provider = Provider.of<TaskProvider>(context);
                        return Form(
                          key: formkey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(15),
                                  boxShadow: [
                                    if (!isDarkTheme)
                                      BoxShadow(
                                        color: Colors.grey.shade300,
                                        blurRadius: 10,
                                        offset: Offset(0, 1),
                                      ),
                                  ],
                                  color: isDarkTheme
                                      ? ColorConstants.Grey800
                                      : ColorConstants.mainWhite,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 15,
                                        vertical: 10,
                                      ),
                                      child: Text(
                                        "Task Details",
                                        style: TextStyle(
                                          color: isDarkTheme
                                              ? ColorConstants.mainWhite
                                              : ColorConstants.mainBlack,
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 15,
                                        vertical: 10,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          // §6 — every field is label + filled input,
                                          // with the required marker on the label and
                                          // any error message as text beneath. The
                                          // field's own container is the only thing
                                          // that draws a border, so an invalid field
                                          // no longer shows two competing outlines.
                                          MoboTextField(
                                            label: "Task Title",
                                            isRequired: true,
                                            hintText: "Enter task title",
                                            controller: titleController,
                                            focusNode: titleNode,
                                            validator: (value) =>
                                                (value == null ||
                                                    value.trim().isEmpty)
                                                ? "Title is Required"
                                                : null,
                                          ),
                                          const SizedBox(height: 20),

                                          if (widget.isEdit) ...[
                                            Consumer<PersonalStageProvider>(
                                              builder: (context, stageProvider, _) {
                                                final stages = stageProvider
                                                    .personalStages;
                                                final current =
                                                    stages.any(
                                                      (st) =>
                                                          st.id ==
                                                          stageProvider
                                                              .personalstageId,
                                                    )
                                                    ? stageProvider
                                                          .personalstageId
                                                    : null;
                                                return MoboFieldShell(
                                                  label: "Stage",
                                                  child: DropdownButtonHideUnderline(
                                                    child: DropdownButton<int>(
                                                      value: current,
                                                      isExpanded: true,
                                                      isDense: true,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                      dropdownColor: isDarkTheme
                                                          ? ColorConstants
                                                                .Grey800
                                                          : ColorConstants
                                                                .mainWhite,
                                                      menuMaxHeight:
                                                          screenHeight * 0.35,
                                                      hint: const Text(
                                                        "Select stage",
                                                      ),
                                                      icon: Icon(
                                                        Icons
                                                            .keyboard_arrow_down,
                                                        color: Colors
                                                            .grey
                                                            .shade600,
                                                      ),
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        color: isDarkTheme
                                                            ? ColorConstants
                                                                  .mainWhite
                                                            : ColorConstants
                                                                  .mainBlack,
                                                      ),
                                                      items: [
                                                        for (final stage
                                                            in stages)
                                                          DropdownMenuItem<int>(
                                                            value: stage.id,
                                                            child: Text(
                                                              stage.name,
                                                            ),
                                                          ),
                                                      ],
                                                      onChanged: (id) async {
                                                        if (id == null) return;
                                                        await stageProvider
                                                            .updatePersonalStage(
                                                              context: context,
                                                              taskId:
                                                                  widget.id!,
                                                              personalStageId:
                                                                  id,
                                                            );
                                                      },
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                            const SizedBox(height: 20),
                                          ],

                                          // §7 — multi-select: chips in the closed
                                          // field, an anchored panel with search, Done
                                          // and square checkboxes when open.
                                          MoboMultiSelectField<int>(
                                            label: "Assignees",
                                            hintText: "Add assignees",
                                            panelTitle: "Select Assignees",
                                            // Union of the fetched list and whatever
                                            // is already selected: an edit seeds its
                                            // assignees from a separately-fetched
                                            // list, and an option missing here renders
                                            // no chip at all.
                                            options: [
                                              for (final user
                                                  in {
                                                    ...addtaskProvider
                                                        .selectedUserItems,
                                                    ...addtaskProvider.userList,
                                                  }.fold<Map<int, UserModel>>(
                                                    {},
                                                    (map, u) {
                                                      map.putIfAbsent(
                                                        u.id,
                                                        () => u,
                                                      );
                                                      return map;
                                                    },
                                                  ).values)
                                                MoboSelectOption<int>(
                                                  value: user.id,
                                                  label: user.name,
                                                ),
                                            ],
                                            selected: addtaskProvider
                                                .selectedUserItems
                                                .map((u) => u.id)
                                                .toList(),
                                            onChanged: (ids) {
                                              addtaskProvider
                                                  .setSelectedUserIds(ids);
                                            },
                                          ),
                                          const SizedBox(height: 20),

                                          MoboTextField(
                                            label: "Deadline",
                                            hintText: "Select date and time",
                                            // Shows the local rendering while the
                                            // controller behind it holds Odoo's UTC
                                            // wire value, so what the user reads
                                            // matches the Odoo web client.
                                            controller:
                                                _deadlineDisplayController,
                                            readOnly: true,
                                            prefixIcon: Padding(
                                              padding: const EdgeInsets.only(
                                                left: 12,
                                                right: 8,
                                              ),
                                              child: HugeIcon(
                                                icon: HugeIcons
                                                    .strokeRoundedCalendar03,
                                                size: 18,
                                                color: Colors.grey.shade500,
                                              ),
                                            ),
                                            suffixIcon:
                                                deadlinecontroller.text.isEmpty
                                                ? null
                                                : IconButton(
                                                    icon: Icon(
                                                      Icons.clear_rounded,
                                                      size: 18,
                                                      color:
                                                          Colors.grey.shade500,
                                                    ),
                                                    onPressed: () => setState(() {
                                                      deadlinecontroller
                                                          .clear();
                                                      _deadlineDisplayController
                                                          .clear();
                                                    }),
                                                  ),
                                            onTap: () async {
                                              final picked =
                                                  await showMoboDateTimePicker(
                                                    context: context,
                                                    initialDateTime:
                                                        OdooDateTime.parse(
                                                          deadlinecontroller
                                                              .text,
                                                        ),
                                                  );
                                              if (picked == null) return;
                                              setState(() {
                                                // Wire value in UTC, display value
                                                // local.
                                                deadlinecontroller.text =
                                                    OdooDateTime.formatDateTime(
                                                      picked,
                                                    );
                                                _deadlineDisplayController
                                                        .text =
                                                    OdooDateTime.displayDateTime(
                                                      picked,
                                                    );
                                              });
                                            },
                                          ),
                                          const SizedBox(height: 20),

                                          Consumer<TagProvider>(
                                            builder:
                                                (context, tagProvider, child) {
                                                  return MoboMultiSelectField<
                                                    int
                                                  >(
                                                    label: "Tags",
                                                    hintText: "Select Tags",
                                                    panelTitle: "Select Tags",
                                                    options: [
                                                      for (final tag
                                                          in {
                                                            ...tagProvider
                                                                .selectedTagItems,
                                                            ...tagProvider
                                                                .tagList,
                                                          }.fold<
                                                            Map<int, TaskTag>
                                                          >({}, (map, t) {
                                                            map.putIfAbsent(
                                                              t.id,
                                                              () => t,
                                                            );
                                                            return map;
                                                          }).values)
                                                        MoboSelectOption<int>(
                                                          value: tag.id,
                                                          label: tag.name,
                                                        ),
                                                    ],
                                                    selected: tagProvider
                                                        .selectedTagItems
                                                        .map((t) => t.id)
                                                        .toList(),
                                                    onChanged: (ids) {
                                                      tagProvider
                                                          .setSelectedTagIds(
                                                            ids,
                                                          );
                                                    },
                                                  );
                                                },
                                          ),
                                          const SizedBox(height: 20),

                                          const MoboFieldLabel(
                                            "Task Description",
                                          ),
                                          const SizedBox(height: 8),
                                          MoboHtmlEditor(
                                            controller: _descriptionEditor,
                                            placeholder: "Add more detail",
                                          ),

                                          // As many stars as this server's priority
                                          // selection has values above "Low", and
                                          // nothing at all until the version is
                                          // known. Gated on `!= "17"` before, which
                                          // an empty version passed — and which hid
                                          // the row entirely on 17, whose priority
                                          // field is the same as 18's.
                                          if (taskProvider.priorityLengthFor(
                                                taskProvider.odooMajorVersion,
                                              ) >
                                              0) ...[
                                            const SizedBox(height: 20),
                                            // Label on the left, stars on the right
                                            // of the same row.
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Text(
                                                  "Priority",
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    color:
                                                        AppTheme.textPrimaryOn(
                                                          isDarkTheme,
                                                        ),
                                                  ),
                                                ),
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: List.generate(
                                                    taskProvider
                                                        .priorityLengthFor(
                                                          taskProvider
                                                              .odooMajorVersion,
                                                        ),
                                                    (index) {
                                                      final filled =
                                                          index <=
                                                          provider
                                                              .selectedIndex;
                                                      return InkWell(
                                                        onTap: () => provider
                                                            .priority(index),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              20,
                                                            ),
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets.all(
                                                                2,
                                                              ),
                                                          child: Icon(
                                                            filled
                                                                ? Icons
                                                                      .star_rounded
                                                                : Icons
                                                                      .star_border_rounded,
                                                            size: 28,
                                                            color: filled
                                                                ? AppTheme
                                                                      .priorityStarColor
                                                                : AppTheme.textSecondaryOn(
                                                                    isDarkTheme,
                                                                  ),
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                          SizedBox(height: 10),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
        // §5 — pinned to the bottom of the screen rather than scrolling away
        // with the form content, so it's always reachable. Just the single
        // confirm button: no Discard here.
        //
        // Gone while offline: there is nothing to save to.
        bottomNavigationBar: ListenableBuilder(
          listenable: ConnectivityStatus.instance,
          builder: (context, _) {
            if (ConnectivityStatus.instance.isOffline) {
              return const SizedBox.shrink();
            }
            return _initialLoading
                ? _buildFooterShimmer(isDarkTheme)
                : SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                      child: MoboFormFooter(
                        useSafeArea: false,
                        showCancel: false,
                        // The 18 above already matches the form card's inset;
                        // the footer's own 16 made the button narrower.
                        horizontalPadding: 0,
                        confirmLabel: widget.isEdit
                            ? "Update Task"
                            : "Add Task",
                        // Deliberately no `isSubmitting`: while a save runs, a
                        // blocking loading dialog sits above the whole form, so the
                        // form underneath stays exactly as the user left it instead
                        // of changing label mid-request.
                        // Disabled until the only required field, the title, is filled
                        // in — rather than always tappable and relying on the
                        // validator to catch it after the fact. When editing, also
                        // disabled until something has actually changed from what the
                        // task opened with, so there is nothing to send for an
                        // untouched edit.
                        //
                        // Also disabled while the screen's own data is still loading:
                        // the edit baselines (_initialUserIds/_initialTagIds/
                        // _initialPriorityIndex) aren't set yet at that point, so
                        // comparing against them read as a spurious change and the
                        // button flashed active for a frame before settling disabled.
                        onConfirm:
                            _initialLoading ||
                                titleController.text.trim().isEmpty ||
                                (widget.isEdit &&
                                    !_hasUnsavedChanges(
                                      addTaskProvider,
                                      tagProvider,
                                      taskProvider,
                                    ))
                            ? null
                            : () => _save(
                                taskProvider,
                                addTaskProvider,
                                tagProvider,
                              ),
                      ),
                    ),
                  );
          },
        ),
      ),
    );
  }
}
