import 'package:flutter/material.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'land_page.dart';
import 'lands.dart';
import 'theme.dart';

class HabitatPage extends StatelessWidget {
  const HabitatPage({
    super.key,
    required this.catalog,
    required this.habitat,
    required this.open,
    required this.toggle,
  });
  final Catalog catalog;
  final String habitat;
  final ValueChanged<Plant> open;
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return Scaffold(
      body: LandPage(
        land: landOf(habitat),
        toggle: toggle,
        share: 0.62,
        grand: true,
        title: landText(s, habitat).name,
        note: Text(landText(s, habitat).about),
        body: RequestView<PlantList>(
          key: ValueKey(s.localeName),
          load: () => catalog.searchTraits(s.localeName, {'habitat': habitat}),
          loading: const PlantGridSkeleton(count: 4),
          content: (data) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.md,
            children: [
              Text(
                s.plantCount(data.count),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              PlantGrid(data.plants, open: open),
              ReviewNotice(data.plants),
            ],
          ),
        ),
      ),
    );
  }
}
