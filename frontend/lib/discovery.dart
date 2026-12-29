import 'package:flutter/material.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

class Explore extends StatefulWidget {
  const Explore({
    super.key,
    required this.catalog,
    required this.open,
    required this.autofocus,
  });
  final bool autofocus;
  final Catalog catalog;
  final ValueChanged<Plant> open;
  @override
  State<Explore> createState() => _ExploreState();
}

class _ExploreState extends State<Explore> {
  final controller = TextEditingController();
  String query = '';
  void search() => setState(() => query = controller.text.trim());
  void clear() {
    controller.clear();
    search();
  }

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
        Semantics(
          header: true,
          child: Text(
            s.catalog,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, _) => TextField(
            controller: controller,
            autofocus: widget.autofocus,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => search(),
            onChanged: (text) {
              if (text.isEmpty) search();
            },
            decoration: InputDecoration(
              hintText: s.search,
              hintMaxLines: 2,
              filled: true,
              fillColor: Palette.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: Space.lg,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Space.radius),
                borderSide: const BorderSide(color: Palette.sage),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Space.radius),
                borderSide: const BorderSide(color: Palette.green, width: 2),
              ),
              prefixIcon: IconButton(
                tooltip: s.find,
                onPressed: search,
                icon: const Icon(Icons.search, color: Palette.green),
              ),
              suffixIcon: value.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: s.clear,
                      icon: const Icon(Icons.close),
                      onPressed: clear,
                    ),
            ),
          ),
        ),
        RequestView<PlantList>(
          key: ValueKey((lang, query)),
          load: () => widget.catalog.explore(lang, query),
          loading: const PlantGridSkeleton(count: 3),
          content: (data) => _Matches(
            data,
            widget.open,
            resetSearch: query.isNotEmpty ? clear : null,
          ),
        ),
      ],
    );
  }
}

class _Matches extends StatelessWidget {
  const _Matches(this.data, this.open, {this.resetSearch, this.resetFilters});
  final PlantList data;
  final ValueChanged<Plant> open;
  final VoidCallback? resetSearch, resetFilters;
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
            Semantics(
              liveRegion: true,
              child: Text(s.matches(data.count), style: t.titleMedium),
            ),
            if (data.plants.any((plant) => !plant.approved)) const DemoNotice(),
          ],
        ),
        if (data.plants.isEmpty)
          CatalogStatus(
            resetSearch != null
                ? s.noMatch
                : resetFilters != null
                ? s.noTraitMatch
                : s.empty,
            icon: Icons.search_off,
            action: resetSearch ?? resetFilters,
            label: resetSearch != null ? s.clearSearch : s.clear,
          )
        else
          PlantGrid(data.plants, open: open),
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
        if (options.isEmpty) {
          return CatalogStatus(s.noOptions, icon: Icons.tune);
        }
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
                style: t.headlineSmall,
              ),
              if (active.isNotEmpty) ...[
                Text(s.activeFilters, style: t.titleMedium),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    for (final o in options)
                      if (active.containsKey(o.code))
                        _FilterButton(
                          label: '${o.label}: ${o.values[active[o.code]]}',
                          remove: () => setState(() => selected.remove(o.code)),
                        ),
                  ],
                ),
              ],
              RequestView<PlantList>(
                key: ValueKey(Uri(queryParameters: active).query),
                load: () => widget.catalog.searchTraits(lang, active),
                loading: const PlantGridSkeleton(count: 3),
                content: (data) => _Matches(
                  data,
                  widget.open,
                  resetFilters: active.isEmpty
                      ? null
                      : () => setState(selected.clear),
                ),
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
              ActionLink(
                s.clear,
                active.isEmpty ? null : () => setState(selected.clear),
              ),
              style: t.headlineSmall,
            ),
            Text(s.optional),
            LayoutBuilder(
              builder: (context, box) => CardRows(
                [
                  for (final option in options)
                    Panel(
                      padding: Space.md,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: Space.sm,
                        children: [
                          Text(option.label, style: t.titleMedium),
                          Wrap(
                            spacing: Space.sm,
                            runSpacing: Space.sm,
                            children: [
                              for (final v in option.values.entries)
                                ChoiceChip(
                                  label: Text(v.value),
                                  showCheckmark: true,
                                  checkmarkColor: Palette.white,
                                  selectedColor: Palette.green,
                                  backgroundColor: Palette.ivory,
                                  side: BorderSide(
                                    color: active[option.code] == v.key
                                        ? Palette.green
                                        : Palette.sage,
                                  ),
                                  shape: const StadiumBorder(),
                                  labelStyle: t.bodyMedium!.copyWith(
                                    color: active[option.code] == v.key
                                        ? Palette.white
                                        : Palette.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: Space.sm,
                                    vertical: Space.sm,
                                  ),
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
                ],
                columns:
                    box.maxWidth >= 620 &&
                        MediaQuery.textScalerOf(context).scale(16) <= 22
                    ? 2
                    : 1,
              ),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
              onPressed: () {
                setState(() => results = true);
                Scrollable.of(context).position.jumpTo(0);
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

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.label, required this.remove});
  final String label;
  final VoidCallback remove;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: Strings.of(context).removeFilter(label),
    child: TextButton.icon(
      onPressed: remove,
      style: TextButton.styleFrom(
        backgroundColor: Palette.sage,
        foregroundColor: Palette.ink,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.sm,
        ),
        minimumSize: const Size(48, 48),
      ),
      iconAlignment: IconAlignment.end,
      icon: const Icon(Icons.cancel, size: 20, color: Palette.green),
      label: Text(label),
    ),
  );
}
