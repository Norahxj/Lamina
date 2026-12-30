import 'package:flutter/material.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

const _habitats = ['mountains', 'valleys', 'sands', 'plains', 'coasts'];

String habitatName(Strings s, String habitat) => switch (habitat) {
  'mountains' => s.mountains,
  'valleys' => s.valleys,
  'sands' => s.sands,
  'plains' => s.plains,
  'coasts' => s.coasts,
  _ => habitat,
};

class SaudiPlants extends StatelessWidget {
  const SaudiPlants({super.key, required this.catalog, required this.open});
  final Catalog catalog;
  final ValueChanged<String> open;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(s.saudi, style: t.headlineSmall)),
        const SizedBox(height: Space.xs),
        Text(s.saudiNote, style: t.bodyLarge),
        const SizedBox(height: Space.xl),
        RequestView<PlantList>(
          key: ValueKey(s.localeName),
          load: () => catalog.explore(s.localeName),
          content: (data) => _panels(s, data.plants),
        ),
      ],
    );
  }

  Widget _panels(Strings s, List<Plant> plants) {
    final pictured = <String>{};
    final panels = <Widget>[];
    for (final habitat in _habitats) {
      final found = plants.where((p) => p.habitats.contains(habitat)).toList();
      if (found.isEmpty) continue;
      final photos = found
          .where((p) => !pictured.contains(p.id))
          .take(3)
          .toList();
      pictured.addAll(photos.map((p) => p.id));
      panels.add(
        _HabitatPanel(
          name: habitatName(s, habitat),
          count: found.length,
          photos: photos.isEmpty ? found.take(1).toList() : photos,
          open: () => open(habitat),
        ),
      );
    }
    if (panels.isEmpty) return CatalogStatus(s.empty);
    return Column(spacing: Space.lg, children: panels);
  }
}

class _HabitatPanel extends StatelessWidget {
  const _HabitatPanel({
    required this.name,
    required this.count,
    required this.photos,
    required this.open,
  });
  final String name;
  final int count;
  final List<Plant> photos;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    return Panel(
      onTap: open,
      padding: Space.sm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 4,
            child: Row(
              spacing: Space.xs,
              children: [
                for (final plant in photos)
                  Expanded(child: PlantPhoto(url: plant.imageUrl)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Space.sm),
            child: Row(
              spacing: Space.sm,
              children: [
                Expanded(child: Text(name, style: t.titleLarge)),
                Text(s.plantCount(count), style: t.bodyMedium),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: Palette.green,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
