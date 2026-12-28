import 'package:flutter/material.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/features/addTask%20screen/model/tag_model.dart';

/// Loads, searches and selects the task tags.
class TagProvider with ChangeNotifier {
  List<TaskTag> tagList = [];
  List<TaskTag> selectedTagItems = [];

  int tagPage = 0;
  String tagQuery = "";

  void clearProvider() {
    selectedTagItems.clear();
    tagQuery = "";
    notifyListeners();
  }

  Future<void> searchTags(String query) async {
    tagQuery = query;
    await fetchTags();
  }

  List<TaskTag> getTags(String query) {
    return tagList
        .where((tag) => tag.name.toLowerCase().contains(query.toLowerCase()))
        .toList();
  }

  /// Replaces the tag selection with [ids]. Counterpart to
  /// [SelectTag]/[removeTagSelection] for the multi-select field, which
  /// reports the whole selection at once.
  void setSelectedTagIds(List<int> ids) {
    // Same reason as setSelectedUserIds: an edit prefills its tags from a
    // separately-fetched list, so a tag not yet in [tagList] must still
    // survive a round trip through the picker.
    TaskTag? lookup(int id) {
      for (final t in tagList) {
        if (t.id == id) return t;
      }
      for (final t in selectedTagItems) {
        if (t.id == id) return t;
      }
      return null;
    }

    selectedTagItems = [
      for (final id in ids)
        if (lookup(id) case final tag?) tag,
    ];
    notifyListeners();
  }

  void removeTagSelection(String tagName) {
    selectedTagItems.removeWhere((item) => item.name == tagName);
    notifyListeners();
  }

  /// Toggles [tag] in the selection, matching by name case-insensitively.
  void SelectTag(TaskTag tag) {
    final exists = selectedTagItems.any(
      (item) => item.name.toLowerCase() == tag.name.toLowerCase(),
    );
    if (exists) {
      selectedTagItems.removeWhere(
        (item) => item.name.toLowerCase() == tag.name.toLowerCase(),
      );
    } else {
      selectedTagItems.add(tag);
    }

    notifyListeners();
  }

  Future<void> fetchTags() async {
    try {
      final tags = await OdooSessionManager.callKwWithCompany({
        'model': 'project.tags',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': tagQuery.isNotEmpty
              ? [
                  ['name', 'ilike', tagQuery],
                ]
              : [],
          'fields': ['id', 'name', 'color'],
          'limit': 8,
        },
      });

      final List<dynamic> items = tags;

      tagList.clear();

      tagList.addAll(items.map((tag) => TaskTag.fromJson(tag)).toList());

      notifyListeners();
    } catch (e) {
      notifyListeners();
    }
  }
}
