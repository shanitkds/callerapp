import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// One bottom-navigation tab.
class NavItem {
  const NavItem({required this.label, required this.icon, required this.selectedIcon});

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The scaffold around the main tabs: the current tab's page plus a
/// bottom [NavigationBar]. Each tab keeps its own navigation stack.
///
/// [items] must be in the same order as the router's shell branches.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    required this.items,
    this.onBranchSelected,
  });

  final StatefulNavigationShell navigationShell;
  final List<NavItem> items;

  /// Called after returning to an already-opened tab (either by switching
  /// back to it, including via `context.go`, or by tapping the active tab
  /// again). First visits are skipped because each tab's `initState` loads it.
  final void Function(BuildContext context, int index)? onBranchSelected;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final Set<int> _visited;
  late int _lastIndex;

  @override
  void initState() {
    super.initState();
    _lastIndex = widget.navigationShell.currentIndex;
    _visited = {_lastIndex};
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final current = widget.navigationShell.currentIndex;
    if (current != _lastIndex) {
      _lastIndex = current;
      final alreadyVisited = !_visited.add(current);
      if (alreadyVisited) _notifyBranchSelected(current);
    }
  }

  void _onSelect(int index) {
    final alreadyHere = index == widget.navigationShell.currentIndex;
    // Tapping the active tab again returns it to its first page.
    widget.navigationShell.goBranch(index, initialLocation: alreadyHere);
    if (alreadyHere) _notifyBranchSelected(index);
  }

  void _notifyBranchSelected(int index) {
    final callback = widget.onBranchSelected;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback(context, index);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: widget.navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: widget.navigationShell.currentIndex,
        onDestinationSelected: _onSelect,
        destinations: [
          for (final item in widget.items)
            NavigationDestination(
              icon: Icon(item.icon),
              selectedIcon: Icon(item.selectedIcon),
              label: item.label,
            ),
        ],
      ),
    );
  }
}
