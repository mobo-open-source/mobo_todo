import 'package:mobo_todo/core/utils/odoo_version.dart';

/// A to-do (`project.task`) with its tags, assignees and state.
class TaskModel {
  final int id;
  final String name;
  final String? description;
  final String? dateDeadline;

  final List<int> activityIds;
  final List<int> tagIds;
  final List<int> userIds;
  final List<String> userNames;

  final String? priority;

  final int? personalStageId;
  final String? personalStageName;

  /// Whether the server considers this task finished.
  ///
  /// Read from whichever field the server carries it in — `state` on 17 and
  /// later, the boolean `is_closed` before that — so the rest of the app
  /// only ever sees one flag. The list could filter Completed/Pending with
  /// a domain before this existed, but had no idea which individual task
  /// was done, so it could neither show it nor offer to change it.
  final bool isDone;

  TaskModel({
    required this.id,
    required this.name,
    this.description,
    this.dateDeadline,
    required this.activityIds,
    required this.tagIds,
    required this.userIds,
    required this.userNames,
    this.priority,
    this.personalStageId,
    this.personalStageName,
    this.isDone = false,
  });

  /// A copy with [isDone] changed, for flipping a row locally before the
  /// server has confirmed the write.
  TaskModel copyWith({bool? isDone}) => TaskModel(
    id: id,
    name: name,
    description: description,
    dateDeadline: dateDeadline,
    activityIds: activityIds,
    tagIds: tagIds,
    userIds: userIds,
    userNames: userNames,
    priority: priority,
    personalStageId: personalStageId,
    personalStageName: personalStageName,
    isDone: isDone ?? this.isDone,
  );

  factory TaskModel.fromMap(Map<String, dynamic> map) {
    final personalStage = map['personal_stage_type_id'];

    return TaskModel(
      id: map['id'] ?? 0,
      name: map['name'] ?? '',

      description: (map['description'] != null && map['description'] != false)
          ? map['description'].toString()
          : null,

      isDone: OdooVersion.isClosedValue(map['state'] ?? map['is_closed']),

      dateDeadline:
          (map['date_deadline'] != null &&
              map['date_deadline'] != false &&
              map['date_deadline'].toString().isNotEmpty)
          ? map['date_deadline'].toString()
          : null,

      activityIds: map['activity_ids'] != null
          ? List<int>.from(map['activity_ids'])
          : [],

      tagIds: map['tag_ids'] != null ? List<int>.from(map['tag_ids']) : [],

      userIds: map['user_ids'] != null ? List<int>.from(map['user_ids']) : [],

      userNames: map['user_names'] != null
          ? List<String>.from(map['user_names'])
          : [],

      priority: (map['priority'] != null && map['priority'] != false)
          ? map['priority'].toString()
          : null,

      personalStageId: (personalStage is List && personalStage.isNotEmpty)
          ? personalStage[0] as int
          : null,

      personalStageName: (personalStage is List && personalStage.length > 1)
          ? personalStage[1] as String
          : null,
    );
  }
}
