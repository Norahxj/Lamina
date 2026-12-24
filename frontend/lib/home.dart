import 'package:flutter/material.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

enum PageTab { home, explore, traits, learn, saudi }

class Home extends StatelessWidget {
  const Home({
    super.key,
    required this.preview,
    required this.retry,
    required this.select,
    required this.open,
  });
  final Future<List<Plant>> preview;
  final VoidCallback retry;
  final ValueChanged<PageTab> select;
  final ValueChanged<Plant> open;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    void explore() => select(PageTab.explore);
    void learn() => select(PageTab.learn);
    Widget shortcut(
      PageTab tab,
      IconData icon,
      String title,
      String hint,
      Color color,
    ) {
      final accent = tab == PageTab.traits ? Palette.green : Palette.ochre;
      return Panel(
        color: color,
        onTap: () => select(tab),
        padding: Space.md,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accent),
            const SizedBox(height: Space.sm),
            Text(title, style: t.titleMedium),
            const SizedBox(height: Space.xs),
            Text(
              hint,
              style: t.bodyMedium!.copyWith(
                color: tab == PageTab.traits ? Palette.muted : Palette.ochre,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('${s.welcome} 🌻', style: t.headlineSmall),
        ),
        const SizedBox(height: Space.xs),
        Text(s.intro, style: t.bodyLarge),
        const SizedBox(height: Space.lg),
        PlantSearch(open: explore),
        const SizedBox(height: Space.md),
        Pair([
          shortcut(
            PageTab.traits,
            Icons.tune,
            s.byTrait,
            s.traitHint,
            Palette.sage,
          ),
          shortcut(
            PageTab.saudi,
            Icons.location_on_outlined,
            s.saudi,
            s.localHint,
            Palette.butter,
          ),
        ]),
        const SizedBox(height: Space.md),
        SectionHeader(s.catalog, ActionLink(s.all, explore)),
        const SizedBox(height: Space.xs),
        FutureBuilder<List<Plant>>(
          future: preview,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Panel(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.xl),
                    child: CircularProgressIndicator(semanticsLabel: s.loading),
                  ),
                ),
              );
            }
            final plants = snapshot.data;
            if (plants == null || plants.isEmpty) {
              return Panel(
                child: Column(
                  children: [
                    const Icon(
                      Icons.eco_outlined,
                      size: 36,
                      color: Palette.green,
                    ),
                    const SizedBox(height: Space.sm),
                    Text(snapshot.hasError ? s.unavailable : s.empty),
                    ActionLink(s.retry, retry),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Pair([for (final p in plants) PlantCard(p, open: open)]),
                const SizedBox(height: Space.xs),
                Text(s.demo, style: t.bodySmall),
              ],
            );
          },
        ),
        const SizedBox(height: Space.lg),
        Panel(
          color: Palette.butter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.md,
                runSpacing: Space.sm,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.wb_sunny_outlined,
                        color: Palette.ochre,
                        size: 22,
                      ),
                      const SizedBox(width: Space.sm),
                      Flexible(child: Text(s.daily, style: t.titleLarge)),
                    ],
                  ),
                  Text(
                    s.withLamina,
                    style: t.bodySmall!.copyWith(color: Palette.ochre),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              Text(s.pending, style: t.titleMedium),
              const SizedBox(height: Space.xs),
              Text(
                s.factHint,
                style: t.bodyMedium!.copyWith(color: Palette.ochre),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ActionLink(s.more, learn, arrow: true),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
