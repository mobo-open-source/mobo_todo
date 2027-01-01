import 'package:flutter/material.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:provider/provider.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';

import 'package:mobo_todo/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_todo/features/addTask%20screen/model/personal_stages_model.dart';

/// Loads the personal stages and moves a task between them.
class PersonalStageProvider with ChangeNotifier {
  List<PersonalStage> personalStages = [];

  int? personalstageId;

  Future<void> PersonalStages() async {
    final session = await OdooSessionManager.getCurrentSession();
    final userId = session!.userId;
    final result = await OdooSessionManager.callKwWithCompany({
      'model': 'project.task.type',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['user_id', '=', userId],
        ],
        'fields': ['id', 'name', 'sequence'],
        'order': 'sequence asc',
      },
    });
    personalStages.clear();
    final stages = result as List;
    personalStages.addAll(stages.map((e) => PersonalStage.fromMap(e)));
    notifyListeners();
  }

  void initstage(int? stage) {
    personalstageId = stage;

    notifyListeners();
  }

  Future<void> updatePersonalStage({
    required BuildContext context,
    required int taskId,
    required int personalStageId,
  }) async {
    try {
      final response = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'write',
        'args': [
          [taskId],
          {'personal_stage_type_id': personalStageId},
        ],
        'kwargs': {},
      });
      personalstageId = personalStageId;
      await PersonalStages();
      initstage(personalStageId);

      // A stage change moves the task between the Pending/Completed filters
      // and shifts the dashboard counts, so both views are re-read — the
      // write used to leave the list showing the task under its old stage.
      if (context.mounted) {
        await Future.wait([
          context.read<TaskProvider>().fetchTasks(),
          context.read<DashBoardProvider>().loadDashboard(context),
        ]);
      }

      if (context.mounted) {
        CustomSnackbar.showSuccess(
          context,
          "Personal stage successfully updated",
        );
      }

      notifyListeners();
    } catch (e) {
      if (context.mounted) {
        CustomSnackbar.showError(
          context,
          "Could not update the personal stage. Please try again.",
        );
      }
    }
  }
}
