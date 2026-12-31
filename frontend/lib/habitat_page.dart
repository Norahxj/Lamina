import 'package:flutter/material.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'saudi_plants.dart';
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
    final t = Theme.of(context).textTheme;
    final gutter = MediaQuery.sizeOf(context).width >= 680
        ? Space.xl
        : Space.lg;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Space.catalogWidth),
            child: Column(
              children: [
                AppBar(
                  backgroundColor: Palette.ivory,
                  centerTitle: true,
                  title: Text(habitatName(s, habitat), style: t.titleLarge),
                  actions: [
                    IconButton(
                      tooltip: s.localeName == 'ar' ? 'English' : 'العربية',
                      icon: const Icon(Icons.translate),
                      onPressed: toggle,
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.all(gutter),
                    children: [
                      RequestView<PlantList>(
                        key: ValueKey(s.localeName),
                        load: () => catalog.searchTraits(s.localeName, {
                          'habitat': habitat,
                        }),
                        loading: const PlantGridSkeleton(count: 4),
                        content: (data) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: Space.md,
                          children: [
                            Text(
                              s.plantCount(data.count),
                              style: t.titleMedium,
                            ),
                            PlantGrid(data.plants, open: open),
                            ReviewNotice(data.plants),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
