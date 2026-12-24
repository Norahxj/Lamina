import 'package:flutter/material.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

class Explore extends StatefulWidget {
  const Explore({super.key, required this.catalog, required this.open});
  final Catalog catalog;
  final ValueChanged<Plant> open;
  @override
  State<Explore> createState() => _ExploreState();
}

class _ExploreState extends State<Explore> {
  final controller = TextEditingController();
  String query = '';
  void search() => setState(() => query = controller.text.trim());
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final lang = s.localeName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        Text(s.catalog, style: Theme.of(context).textTheme.headlineSmall),
        SearchBar(
          controller: controller,
          hintText: s.search,
          backgroundColor: const WidgetStatePropertyAll(Palette.white),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Space.radius),
            ),
          ),
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => search(),
          onChanged: (text) {
            if (text.isEmpty) search();
          },
          leading: IconButton(
            tooltip: s.find,
            onPressed: search,
            icon: const Icon(Icons.search, color: Palette.green),
          ),
          trailing: [
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: s.clear,
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        controller.clear();
                        search();
                      },
                    ),
            ),
          ],
        ),
        RequestView<PlantList>(
          key: ValueKey((lang, query)),
          load: () => widget.catalog.explore(lang, query),
          content: (data) =>
              _Matches(data, widget.open, filtered: query.isNotEmpty),
        ),
      ],
    );
  }
}

class _Matches extends StatelessWidget {
  const _Matches(this.data, this.open, {required this.filtered});
  final PlantList data;
  final ValueChanged<Plant> open;
  final bool filtered;
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(s.matches(data.count), style: t.titleMedium),
            Text(s.demo, style: t.bodySmall),
          ],
        ),
        if (data.plants.isEmpty)
          Panel(child: Text(filtered ? s.noMatch : s.empty)),
        for (int i = 0; i < data.plants.length; i += 2)
          Pair([
            for (final p in data.plants.skip(i).take(2))
              PlantCard(p, open: open),
          ]),
      ],
    );
  }
}

class TraitSearch extends StatefulWidget {
  const TraitSearch({super.key, required this.catalog, required this.open});
  final Catalog catalog;
  final ValueChanged<Plant> open;
  @override
  State<TraitSearch> createState() => _TraitSearchState();
}

class _TraitSearchState extends State<TraitSearch> {
  final selected = <String, String>{};
  bool results = false;
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    final lang = s.localeName;
    return RequestView<List<TraitOption>>(
      key: ValueKey(lang),
      load: () => widget.catalog.options(lang),
      content: (options) {
        if (options.isEmpty) return Panel(child: Text(s.noOptions));
        final active = {
          for (final o in options)
            if (o.values.containsKey(selected[o.code]))
              o.code: selected[o.code]!,
        };
        if (results) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.md,
            children: [
              SectionHeader(
                s.results,
                ActionLink(
                  s.editFilters,
                  () => setState(() => results = false),
                ),
              ),
              if (active.isNotEmpty)
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.xs,
                  children: [
                    for (final o in options)
                      if (active.containsKey(o.code))
                        InputChip(
                          deleteIcon: const Icon(Icons.cancel),
                          backgroundColor: Palette.sage,
                          label: Text(
                            '${o.label}: ${o.values[active[o.code]]}',
                          ),
                          onDeleted: () =>
                              setState(() => selected.remove(o.code)),
                        ),
                  ],
                ),
              RequestView<PlantList>(
                key: ValueKey(Uri(queryParameters: active).query),
                load: () => widget.catalog.searchTraits(lang, active),
                content: (data) =>
                    _Matches(data, widget.open, filtered: active.isNotEmpty),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.md,
          children: [
            SectionHeader(
              s.byTrait,
              ActionLink(s.clear, () => setState(selected.clear)),
            ),
            Text(s.optional),
            for (final option in options)
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Space.sm,
                  children: [
                    Text(option.label, style: t.titleMedium),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.xs,
                      children: [
                        for (final v in option.values.entries)
                          ChoiceChip(
                            label: Text(v.value),
                            selectedColor: Palette.sage,
                            selected: active[option.code] == v.key,
                            onSelected: (on) => setState(() {
                              if (on) {
                                selected[option.code] = v.key;
                              } else {
                                selected.remove(option.code);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
              onPressed: () {
                setState(() => results = true);
                Scrollable.ensureVisible(context, duration: Duration.zero);
              },
              icon: const Icon(Icons.search),
              label: Text(s.showResults),
            ),
          ],
        );
      },
    );
  }
}
