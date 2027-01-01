import 'package:flutter/material.dart';
import 'package:flutter_snake_navigationbar/flutter_snake_navigationbar.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/activity%20screen/screens/activity_screen.dart';
import 'package:mobo_todo/features/task%20screen/screens/all_task_screen.dart';
import 'package:mobo_todo/features/dashboard%20screen/screens/dashboard_screen.dart';
import 'package:provider/provider.dart';
import 'package:mobo_todo/shared/widgets/dialogs/app_update_alert.dart';

/// The app's bottom navigation bar (§13) — an animated "snake" indicator
/// that slides beneath the selected tab.
///
/// Fixed `height: 70` and `elevation: 8`: this is the one navigation element
/// the style guide allows a real elevation/shadow. The selected label is one
/// step larger and bolder than the unselected one (12/w600 vs 11/w500).
///
/// Tabs are hosted in a lazy [IndexedStack]. Previously the body was
/// `screens[selectedScreen]`, which swaps one widget type for another —
/// Flutter tears down the old tab's State and builds the new one from
/// scratch, so `initState` re-ran and every tap re-fetched everything.
/// Keeping each tab alive means a tab loads **once**, the first time it is
/// opened, and a switch back to it is instant. Pull-to-refresh on the
/// Dashboard and Task tabs is how a user asks for fresh data after that.
class BottomNavig extends StatefulWidget {
  const BottomNavig({super.key});

  @override
  State<BottomNavig> createState() => _BottomNavigState();
}

class _BottomNavigState extends State<BottomNavig> {
  static const List<_NavTab> _tabs = [
    _NavTab(icon: HugeIcons.strokeRoundedDashboardSquare02, label: 'Dashboard'),
    _NavTab(icon: HugeIcons.strokeRoundedTask01, label: 'All Task'),
    _NavTab(icon: HugeIcons.strokeRoundedActivity01, label: 'Activity'),
  ];

  /// Tabs the user has actually opened.
  ///
  /// An [IndexedStack] builds every child eagerly, which would fire all
  /// three tabs' initial fetches on launch — including the Activity tab a
  /// user may never open. Only visited tabs get a real screen; the rest stay
  /// empty until first opened.
  final Set<int> _visitedTabs = {0};

  /// The account the currently-built tabs belong to.
  int? _builtForEpoch;

  Widget _screenFor(int index) {
    switch (index) {
      case 0:
        return const DashboardScreen();
      case 1:
        return const TaskScreen();
      default:
        return const ActivityScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    final surfaces = context.surfaces;

    // The brand (mobo) colour in both modes, matching the indicator above it.
    final Color selectedColor = AppTheme.primaryColor;
    final Color unselectedColor = isDark
        ? surfaces.textSecondary
        : Colors.black;

    // The update check sits on this screen: it is reached only after sign-in
    // and the app lock, so the dialog never covers either.
    return AppUpdateAlert(
      child: Consumer<DashBoardProvider>(
        builder: (context, provider, child) {
          // An account change resets which tabs count as visited, so the new
          // account starts on a freshly built Dashboard rather than inheriting
          // the previous account's live tab states.
          if (_builtForEpoch != provider.accountEpoch) {
            _builtForEpoch = provider.accountEpoch;
            _visitedTabs
              ..clear()
              ..add(provider.selectedScreen);
          } else {
            _visitedTabs.add(provider.selectedScreen);
          }

          return Scaffold(
            body: IndexedStack(
              // Rebuilding under a new key is what tears every tab down on an
              // account switch; without it they would keep serving the
              // previous account's already-loaded state.
              key: ValueKey(provider.accountEpoch),
              index: provider.selectedScreen,
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  _visitedTabs.contains(i)
                      ? _screenFor(i)
                      : const SizedBox.shrink(),
              ],
            ),
            bottomNavigationBar: SnakeNavigationBar.color(
              behaviour: SnakeBarBehaviour.pinned,
              snakeShape: SnakeShape.indicator,
              padding: EdgeInsets.zero,
              height: 70,
              elevation: 8,
              backgroundColor: isDark ? surfaces.card : AppTheme.white,
              shadowColor: isDark ? surfaces.shadow : Colors.grey[200]!,
              snakeViewColor: colorScheme.primary,
              selectedItemColor: selectedColor,
              unselectedItemColor: unselectedColor,
              showSelectedLabels: true,
              showUnselectedLabels: true,
              currentIndex: provider.selectedScreen,
              onTap: (value) => provider.screens(value),
              selectedLabelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selectedColor,
              ),
              unselectedLabelStyle: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: isDark ? surfaces.textSecondary : Colors.grey[600],
              ),
              items: [
                for (final tab in _tabs)
                  BottomNavigationBarItem(
                    icon: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: HugeIcon(icon: tab.icon, color: unselectedColor),
                    ),
                    activeIcon: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: HugeIcon(icon: tab.icon, color: selectedColor),
                    ),
                    label: tab.label,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Icon and label of one bottom navigation tab.
class _NavTab {
  final List<List<dynamic>> icon;
  final String label;

  const _NavTab({required this.icon, required this.label});
}
