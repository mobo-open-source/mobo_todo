import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards the unique `heroTag` on each tab's FloatingActionButton.
///
/// The bottom navigation hosts tabs in an [IndexedStack], so every visited
/// tab stays mounted at once. Two FABs both carrying Flutter's
/// `<default FloatingActionButton tag>` are then in the same route subtree,
/// and the next route transition throws "There are multiple heroes that
/// share the same tag within a subtree".
///
/// The assertion is made against the source rather than by pumping the real
/// screens: those need the full provider graph and a live Odoo session, and
/// a synthetic two-FAB tree does not reliably reproduce the collision. This
/// at least fails loudly if someone deletes a tag as apparent noise.
void main() {
  final fabScreens = {
    'dashboard': 'lib/features/dashboard screen/screens/dashboard_screen.dart',
    'tasks': 'lib/features/task screen/screens/all_task_screen.dart',
  };

  test('every tab FAB declares an explicit heroTag', () {
    for (final entry in fabScreens.entries) {
      final source = File(entry.value).readAsStringSync();

      expect(
        source,
        contains('floatingActionButton: FloatingActionButton('),
        reason: '${entry.key}: expected a FAB in this screen',
      );
      expect(
        source,
        contains('heroTag:'),
        reason:
            '${entry.key}: its FAB needs an explicit heroTag, or it collides '
            'with the other tab\'s FAB while both are mounted',
      );
    }
  });

  test('the tab FAB hero tags are distinct', () {
    final tags = <String, String>{};
    final tagPattern = RegExp(r"heroTag:\s*'([^']+)'");

    for (final entry in fabScreens.entries) {
      final source = File(entry.value).readAsStringSync();
      final match = tagPattern.firstMatch(source);
      expect(match, isNotNull, reason: '${entry.key}: no literal heroTag');
      tags[entry.key] = match!.group(1)!;
    }

    expect(
      tags.values.toSet().length,
      tags.length,
      reason:
          'two tabs sharing a tag is the same crash as no tag at all: $tags',
    );
  });

  testWidgets('unique hero tags let two mounted FABs survive a transition', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IndexedStack(
            index: 0,
            children: [
              Scaffold(
                floatingActionButton: FloatingActionButton(
                  heroTag: 'dashboard_add_task_fab',
                  onPressed: () {},
                  child: const Icon(Icons.add),
                ),
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const Scaffold(body: Text('next')),
                      ),
                    ),
                    child: const Text('go'),
                  ),
                ),
              ),
              Scaffold(
                floatingActionButton: FloatingActionButton(
                  heroTag: 'task_list_add_task_fab',
                  onPressed: () {},
                  child: const Icon(Icons.add),
                ),
                body: const SizedBox(),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
