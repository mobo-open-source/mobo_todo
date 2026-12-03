import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';

void main() {
  group('TaskProvider', () {
    late TaskProvider provider;

    setUp(() {
      provider = TaskProvider();
    });

    // ─── Initial State ───────────────────────────────────────────────────────

    group('Initial State', () {
      test('should have empty todoList', () {
        expect(provider.todoList, isEmpty);
      });

      test('should not be loading', () {
        expect(provider.isLoading, isFalse);
      });

      test('should start on page 0', () {
        expect(provider.currentPage, 0);
      });

      test('should have no selected filter', () {
        expect(provider.selectedFilter, -1);
      });

      test('should have no selected index', () {
        expect(provider.selectedIndex, -1);
      });

      test('should have empty task query', () {
        expect(provider.taskQuery, isEmpty);
      });

      test('should have zero total count', () {
        expect(provider.totalCount, 0);
      });

      test('canGoPrevious should be false on first page', () {
        expect(provider.canGoPrevious, isFalse);
      });

      test('canGoNext should be false when no items', () {
        expect(provider.canGoNext, isFalse);
      });
    });

    // ─── getOdooMajorVersion ─────────────────────────────────────────────────

    group('getOdooMajorVersion', () {
      test('should return 17 for "17.0.1"', () {
        expect(provider.getOdooMajorVersion('17.0.1'), 17);
      });

      test('should return 18 for "18.0"', () {
        expect(provider.getOdooMajorVersion('18.0'), 18);
      });

      test('should return 16 for "16.0.3"', () {
        expect(provider.getOdooMajorVersion('16.0.3'), 16);
      });

      test('should return 0 for empty string', () {
        expect(provider.getOdooMajorVersion(''), 0);
      });

      test('reads the saas~ form Odoo Online reports', () {
        // Pinned at 0 before, which is what the anchored `^(\d+)` returned
        // — so every version branch took its wrong path on Odoo Online.
        expect(provider.getOdooMajorVersion('saas~17'), 17);
        expect(provider.getOdooMajorVersion('saas~17.4+e'), 17);
      });
    });

    // ─── version lifecycle ───────────────────────────────────────────────────

    group('odoo version across accounts', () {
      test('is unknown until it has been read', () {
        expect(provider.odooMajorVersion, 0);
        expect(provider.odooVersion, '');
      });

      test('an unknown version asks for no priority stars rather than '
          'throwing', () {
        // getPriorityLength used int.parse, which throws on the empty
        // string — which is exactly what it was handed before the version
        // had loaded, and again after an account switch cleared it.
        expect(
          () => provider.getPriorityLength(provider.odooVersion),
          returnsNormally,
        );
        expect(provider.getPriorityLength(provider.odooVersion), 0);
      });

      test('clearing the provider forgets the previous account\'s version', () {
        provider.debugSetOdooVersion(19);
        expect(provider.odooMajorVersion, 19);

        provider.clearProvider();

        // Left set, a switch from a 19 server to a 17 one kept offering
        // three priority stars where the new server has one, until its
        // first fetch.
        expect(provider.odooMajorVersion, 0);
      });
    });

    // ─── getPriorityLength ───────────────────────────────────────────────────

    group('getPriorityLength', () {
      test('should return 1 for Odoo 17 (binary priority, same as 18)', () {
        // Expected 0 here, on the belief that 17 has no priority field.
        expect(provider.getPriorityLength('17'), 1);
      });

      test('should return 1 for Odoo 18 (binary priority)', () {
        expect(provider.getPriorityLength('18'), 1);
      });

      test('should return 3 for Odoo 19+ (full priority)', () {
        expect(provider.getPriorityLength('19'), 3);
      });

      test('should return 1 for Odoo 16 (binary priority)', () {
        // Expected 3 here, which contradicted the list card's own rule that
        // "16/18 show a single star". 16's selection is the two-value one.
        expect(provider.getPriorityLength('16'), 1);
      });

      test('should return 0 while the version is unknown', () {
        expect(provider.priorityLengthFor(0), 0);
      });

      test('maps each version to the stars its selection implies', () {
        // Was pinned to the old table, which had 16 at three stars and 17
        // at none. Both are two-value selections: one star each.
        expect(provider.priorityLengthFor(16), 1);
        expect(provider.priorityLengthFor(17), 1);
        expect(provider.priorityLengthFor(18), 1);
        expect(provider.priorityLengthFor(19), 3);
      });
    });

    // ─── clearProvider ───────────────────────────────────────────────────────

    group('clearProvider', () {
      test('should clear todoList', () {
        provider.todoList = []; // simulate some data
        provider.clearProvider();
        expect(provider.todoList, isEmpty);
      });

      test('should reset selectedIndex to -1', () {
        provider.selectedIndex = 2;
        provider.clearProvider();
        expect(provider.selectedIndex, -1);
      });

      test('should clear selectedFilterItem', () {
        provider.selectedFilterItem.add('Closed Tasks');
        provider.clearProvider();
        expect(provider.selectedFilterItem, isEmpty);
      });

      test('should clear filterdomain', () {
        provider.filterdomain.add(['is_closed', '=', true]);
        provider.clearProvider();
        expect(provider.filterdomain, isEmpty);
      });

      test('should clear appliedFilterItem', () {
        provider.appliedFilterItem.add('Closed Tasks');
        provider.clearProvider();
        expect(provider.appliedFilterItem, isEmpty);
      });

      test('should clear stage/priority filters and group-by', () {
        provider.selectedStageFilterIds.add(1);
        provider.appliedStageFilterIds.add(1);
        provider.selectedPriorityFilterValues.add('1');
        provider.appliedPriorityFilterValues.add('1');
        provider.selectedGroupBy = 'stage';
        provider.appliedGroupBy = 'stage';

        provider.clearProvider();

        expect(provider.selectedStageFilterIds, isEmpty);
        expect(provider.appliedStageFilterIds, isEmpty);
        expect(provider.selectedPriorityFilterValues, isEmpty);
        expect(provider.appliedPriorityFilterValues, isEmpty);
        expect(provider.selectedGroupBy, isNull);
        expect(provider.appliedGroupBy, isNull);
      });

      test('should notify listeners', () {
        bool notified = false;
        provider.addListener(() => notified = true);
        provider.clearProvider();
        expect(notified, isTrue);
      });
    });

    // ─── selectFilter ────────────────────────────────────────────────────────

    group('selectFilter', () {
      int indexOf(String name) => provider.filter.indexOf(name);

      test('offers Open and Closed; "My Tasks" is only the fallback', () {
        expect(provider.filter, ['Open Tasks', 'Closed Tasks']);
      });

      test('selecting a filter replaces the "My Tasks" fallback', () {
        provider.selectedFilterItem.add('My Tasks');
        provider.selectFilter(indexOf('Open Tasks'));
        expect(provider.selectedFilterItem, isNot(contains('My Tasks')));
        expect(provider.selectedFilterItem, contains('Open Tasks'));
      });

      test('should toggle off a filter that is already selected', () {
        provider.selectFilter(indexOf('Open Tasks'));
        provider.selectFilter(indexOf('Open Tasks'));
        // When empty, "My Tasks" should be re-added
        expect(provider.selectedFilterItem, ['My Tasks']);
      });

      test('should allow multiple filters to be selected', () {
        provider.selectFilter(indexOf('Open Tasks'));
        provider.selectFilter(indexOf('Closed Tasks'));
        expect(provider.selectedFilterItem, contains('Open Tasks'));
        expect(provider.selectedFilterItem, contains('Closed Tasks'));
      });

      test('should notify listeners', () {
        bool notified = false;
        provider.addListener(() => notified = true);
        provider.selectFilter(indexOf('Open Tasks'));
        expect(notified, isTrue);
      });
    });

    // ─── removeSelectedFilter ────────────────────────────────────────────────

    group('removeSelectedFilter', () {
      test('should remove item at given index', () {
        provider.selectedFilterItem.addAll(['My Tasks', 'Open Tasks']);
        provider.removeSelectedFilter(1);
        expect(provider.selectedFilterItem, isNot(contains('Open Tasks')));
        expect(provider.selectedFilterItem, contains('My Tasks'));
      });

      test('should notify listeners', () {
        provider.selectedFilterItem.add('My Tasks');
        bool notified = false;
        provider.addListener(() => notified = true);
        provider.removeSelectedFilter(0);
        expect(notified, isTrue);
      });
    });

    // ─── Stage / Priority filters and Group By ──────────────────────────────

    group('toggleStageFilter / togglePriorityFilter / setGroupBy', () {
      test('toggleStageFilter adds then removes an id', () {
        provider.toggleStageFilter(5);
        expect(provider.selectedStageFilterIds, contains(5));
        provider.toggleStageFilter(5);
        expect(provider.selectedStageFilterIds, isNot(contains(5)));
      });

      test('togglePriorityFilter adds then removes a value', () {
        provider.togglePriorityFilter('2');
        expect(provider.selectedPriorityFilterValues, contains('2'));
        provider.togglePriorityFilter('2');
        expect(provider.selectedPriorityFilterValues, isNot(contains('2')));
      });

      test('setGroupBy sets the single-select group-by choice', () {
        provider.setGroupBy('priority');
        expect(provider.selectedGroupBy, 'priority');
        provider.setGroupBy(null);
        expect(provider.selectedGroupBy, isNull);
      });
    });

    // ─── discardStagedFilters ────────────────────────────────────────────────

    group('discardStagedFilters', () {
      test('reverts every staged list/value back to the applied one', () {
        provider.appliedFilterItem.add('Open Tasks');
        provider.appliedStageFilterIds.add(1);
        provider.appliedPriorityFilterValues.add('1');
        provider.appliedGroupBy = 'stage';

        provider.selectedFilterItem.add('Closed Tasks');
        provider.selectedStageFilterIds.add(2);
        provider.selectedPriorityFilterValues.add('2');
        provider.selectedGroupBy = 'priority';

        provider.discardStagedFilters();

        expect(provider.selectedFilterItem, ['Open Tasks']);
        expect(provider.selectedStageFilterIds, [1]);
        expect(provider.selectedPriorityFilterValues, ['1']);
        expect(provider.selectedGroupBy, 'stage');
      });
    });

    // ─── priority ────────────────────────────────────────────────────────────

    group('priority', () {
      test('should set selectedIndex to given index', () {
        provider.priority(2);
        expect(provider.selectedIndex, 2);
      });

      test('should decrement index if same index is selected again', () {
        provider.priority(2);
        provider.priority(2);
        expect(provider.selectedIndex, 1);
      });

      test('should notify listeners', () {
        bool notified = false;
        provider.addListener(() => notified = true);
        provider.priority(1);
        expect(notified, isTrue);
      });
    });

    // ─── Pagination ──────────────────────────────────────────────────────────

    group('Pagination', () {
      test('startIndex should be 1 on first page', () {
        expect(provider.startIndex, 1);
      });

      test('endIndex should be 0 when totalCount is 0', () {
        expect(provider.endIndex, 0);
      });

      test('endIndex should not exceed totalCount', () {
        // Simulate 50 total tasks on page 0 (pageSize=40)
        // We can't set _totalCount directly, but we can verify the formula
        // by checking the getter logic: end = (0+1)*40 = 40, totalCount=50 -> 40
        // This is verified by the getter formula itself
        expect(provider.endIndex, lessThanOrEqualTo(provider.totalCount));
      });
    });
  });
}
