import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:provider/provider.dart';

/// Stands in for a real tab: counts how many times its State is created, so
/// the test can tell "kept alive" from "rebuilt from scratch".
class _CountingTab extends StatefulWidget {
  final String name;
  final Map<String, int> initCounts;

  const _CountingTab({required this.name, required this.initCounts});

  @override
  State<_CountingTab> createState() => _CountingTabState();
}

class _CountingTabState extends State<_CountingTab> {
  @override
  void initState() {
    super.initState();
    // initState is where each real tab kicks off its fetch.
    widget.initCounts[widget.name] = (widget.initCounts[widget.name] ?? 0) + 1;
  }

  @override
  Widget build(BuildContext context) => Text(widget.name);
}

/// Mirrors the hosting strategy in BottomNavig: a lazy, epoch-keyed
/// IndexedStack driven by DashBoardProvider.
class _Host extends StatefulWidget {
  final Map<String, int> initCounts;
  const _Host(this.initCounts);

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final Set<int> _visited = {0};
  int? _builtForEpoch;

  static const _names = ['dashboard', 'tasks', 'activity'];

  @override
  Widget build(BuildContext context) {
    return Consumer<DashBoardProvider>(
      builder: (context, provider, _) {
        if (_builtForEpoch != provider.accountEpoch) {
          _builtForEpoch = provider.accountEpoch;
          _visited
            ..clear()
            ..add(provider.selectedScreen);
        } else {
          _visited.add(provider.selectedScreen);
        }

        return IndexedStack(
          key: ValueKey(provider.accountEpoch),
          index: provider.selectedScreen,
          children: [
            for (var i = 0; i < _names.length; i++)
              _visited.contains(i)
                  ? _CountingTab(name: _names[i], initCounts: widget.initCounts)
                  : const SizedBox.shrink(),
          ],
        );
      },
    );
  }
}

void main() {
  late DashBoardProvider provider;
  late Map<String, int> initCounts;

  Future<void> pump(WidgetTester tester) async {
    provider = DashBoardProvider();
    initCounts = {};
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(home: _Host(initCounts)),
      ),
    );
  }

  testWidgets('a tab loads once, not on every switch back', (tester) async {
    await pump(tester);
    expect(initCounts['dashboard'], 1);

    provider.screens(1);
    await tester.pump();
    expect(initCounts['tasks'], 1);

    // Back to Dashboard: it must NOT re-initialise, which is what made
    // every tab tap re-fetch everything.
    provider.screens(0);
    await tester.pump();
    expect(
      initCounts['dashboard'],
      1,
      reason: 'returning to a tab must reuse its state, not reload it',
    );

    provider.screens(1);
    await tester.pump();
    expect(initCounts['tasks'], 1);
  });

  testWidgets('an unvisited tab never loads', (tester) async {
    await pump(tester);

    provider.screens(1);
    await tester.pump();

    expect(
      initCounts['activity'],
      isNull,
      reason: 'an IndexedStack builds all children eagerly unless made lazy',
    );
  });

  testWidgets('an account change rebuilds every tab', (tester) async {
    await pump(tester);

    provider.screens(1);
    await tester.pump();
    expect(initCounts['dashboard'], 1);
    expect(initCounts['tasks'], 1);

    // clearProvider() is what the account-switch paths call.
    provider.clearProvider();
    await tester.pump();

    expect(provider.selectedScreen, 0);
    expect(
      initCounts['dashboard'],
      2,
      reason: 'the new account must get a freshly built Dashboard',
    );

    // The old Tasks tab is gone, so opening it loads for the new account.
    provider.screens(1);
    await tester.pump();
    expect(initCounts['tasks'], 2);
  });
}
