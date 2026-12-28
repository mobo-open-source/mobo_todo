import 'package:flutter/material.dart';
import 'package:mobo_todo/core/utils/odoo_datetime.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/features/addTask%20screen/model/tag_model.dart';
import 'package:mobo_todo/features/addTask%20screen/model/user_model.dart';

/// Loads the tags and users of the open task and tracks its deadline.
class TaskDetailsProvider with ChangeNotifier {
  List<TaskTag> allTags = [];
  List<UserModel> allUSers = [];
  bool isUrgent = false;

  Color deadline(String deadline) {
    if (deadline == "2 days ago" ||
        deadline == "3 days ago" ||
        deadline == "1 days ago" ||
        deadline == "4 days ago" ||
        deadline == "Yesterday") {
      isUrgent = true;
      return Colors.red;
    } else if (deadline == "Today") {
      isUrgent = true;
      return Colors.yellow.shade800;
    } else {
      isUrgent = false;
      return Colors.black;
    }
  }

  String deadlineAgo(String? date) {
    // Parsed through OdooDateTime: the wire value is UTC, and reading it as
    // local (which DateTime.tryParse does, since the string carries no zone
    // marker) put the deadline hours away from what Odoo shows — enough to
    // report the wrong day either side of midnight.
    final deadline = OdooDateTime.parse(date);
    if (deadline == null) return "";

    final now = DateTime.now();
    // Compared day-to-day in local time, so "Today" means the user's today.
    final diff = DateTime(
      deadline.year,
      deadline.month,
      deadline.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;

    if (diff == 0) return "Today";
    if (diff == -1) return "Yesterday";
    if (diff == 1) return "Tomorrow";

    if (diff < 0) {
      return "${diff.abs()} days ago";
    } else {
      return "in $diff days";
    }
  }

  Future<void> fetchAllTags() async {
    try {
      final tags = await OdooSessionManager.callKwWithCompany({
        'model': 'project.tags',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': ['id', 'name', 'color'],
        },
      });
      final List<dynamic> items = tags;
      allTags.clear();
      allTags.addAll(items.map((tag) => TaskTag.fromJson(tag)).toList());

      notifyListeners();
    } catch (e) {
      notifyListeners();
    }
  }

  Future<void> fetchAllUsers() async {
    final userResult = await OdooSessionManager.callKwWithCompany({
      'model': 'res.users',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['share', '=', false],
          ['active', '=', true],
        ],
        'fields': ['id', 'name', "image_1920"],
      },
    });
    final List<dynamic> users = userResult;
    allUSers.clear();
    notifyListeners();
    allUSers = users.map((user) => UserModel.fromJson(user)).toList();
  }
}
