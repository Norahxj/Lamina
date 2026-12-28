import 'package:flutter/material.dart';
import 'theme.dart';

typedef Destination = ({IconData icon, String label});

class SideNavigation extends StatelessWidget {
  const SideNavigation({
    super.key,
    required this.destinations,
    required this.selected,
    required this.select,
  });
  final List<Destination> destinations;
  final int selected;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(
      context,
    ).textTheme.bodySmall!.copyWith(color: Palette.green);
    return NavigationRail(
      backgroundColor: Palette.ivory,
      indicatorColor: Palette.butter,
      labelType: NavigationRailLabelType.all,
      minWidth: 96,
      selectedIndex: selected,
      onDestinationSelected: select,
      selectedLabelTextStyle: label.copyWith(fontWeight: FontWeight.w600),
      unselectedLabelTextStyle: label,
      destinations: [
        for (final item in destinations)
          NavigationRailDestination(
            icon: Icon(item.icon, color: Palette.green),
            label: Text(item.label),
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
          ),
      ],
    );
  }
}

class BottomNavigation extends StatelessWidget {
  const BottomNavigation({
    super.key,
    required this.destinations,
    required this.selected,
    required this.select,
  });
  final List<Destination> destinations;
  final int selected;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Space.maxWidth),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Palette.sage)),
          ),
          child: NavigationBar(
            backgroundColor: Palette.ivory,
            elevation: 0,
            height: 74,
            indicatorColor: Palette.butter,
            selectedIndex: selected,
            onDestinationSelected: select,
            labelTextStyle: WidgetStateProperty.resolveWith(
              (states) => Theme.of(context).textTheme.bodySmall!.copyWith(
                color: Palette.green,
                fontWeight: states.contains(WidgetState.selected)
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
            destinations: [
              for (final item in destinations)
                NavigationDestination(
                  icon: Icon(item.icon, color: Palette.green),
                  label: item.label,
                  tooltip: '',
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
