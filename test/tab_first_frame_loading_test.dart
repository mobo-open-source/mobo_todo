import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:provider/provider.dart';

/// A stand-in for a tab screen: marks its provider busy synchronously in
/// initState (as the real screens now do) and starts its "fetch" from a
/// post-frame callback (as they always have).
class _Tab extends StatefulWidget {
  final List<String> frames;
  const _Tab(this.frames);

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  @override
  void initState() {
    super.initState();
    context.read<TaskProvider>().markBusy();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Stands in for fetchTasks() completing.
      context.read<TaskProvider>()
        ..debugMarkLoadCompleted()
        ..notifyListeners();
    });
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<TaskProvider>().isBusy;
    widget.frames.add(busy ? 'loading' : 'content');
    return Text(busy ? 'loading' : 'content');
  }
}

void main() {
  testWidgets('a tab opens on its loading state, never on stale content', (
    tester,
  ) async {
    // The provider already holds finished data — the case that produced the
    // flicker, since the Dashboard fetches tasks before the Tasks tab is
    // ever opened.
    final tasks = TaskProvider()..debugMarkLoadCompleted();
    expect(tasks.isBusy, isFalse, reason: 'precondition: data is loaded');

    final frames = <String>[];

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: tasks,
        child: MaterialApp(home: _Tab(frames)),
      ),
    );

    expect(
      frames.first,
      'loading',
      reason:
          'the first painted frame must be the shimmer; showing content here '
          'is the "content, then loading, then content" flicker',
    );

    await tester.pumpAndSettle();
    expect(frames.last, 'content');

    // Content must never appear before loading does.
    expect(frames.indexOf('loading'), lessThan(frames.indexOf('content')));
  });

  group('markBusy is synchronous and silent', () {
    test('TaskProvider', () {
      final provider = TaskProvider()..debugMarkLoadCompleted();
      var notifications = 0;
      provider.addListener(() => notifications++);

      provider.markBusy();

      expect(provider.isLoading, isTrue);
      expect(
        notifications,
        0,
        reason:
            'notifying during initState would mark ancestors dirty mid-build',
      );
    });

    test('DashBoardProvider', () {
      final provider = DashBoardProvider();
      var notifications = 0;
      provider.addListener(() => notifications++);

      provider.markBusy();

      expect(provider.isLoading, isTrue);
      expect(provider.isBusy, isTrue);
      expect(notifications, 0);
    });

    test('ActivityProvider', () {
      final provider = ActivityProvider();
      var notifications = 0;
      provider.addListener(() => notifications++);

      provider.markBusy();

      expect(provider.isloding, isTrue);
      expect(notifications, 0);
    });
  });

  test('clearProvider leaves the activity list busy, not empty', () {
    final provider = ActivityProvider()..clearProvider();

    expect(
      provider.isloding,
      isTrue,
      reason: 'the next account must shimmer, not flash an empty state',
    );
    expect(provider.activity, isEmpty);
  });
}
