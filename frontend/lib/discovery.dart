import 'package:flutter/material.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'land_page.dart';
import 'lands.dart';
import 'theme.dart';

class Explore extends StatefulWidget {
  const Explore({
    super.key,
    required this.bar,
    required this.catalog,
    required this.open,
    required this.identify,
    required this.autofocus,
  });
  final Widget bar;
  final bool autofocus;
  final Catalog catalog;
  final ValueChanged<Plant> open;
  final VoidCallback identify;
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
    return LandPage(
      land: landOf('valleys'),
      bar: widget.bar,
      title: s.catalog,
      action: Row(
        spacing: Space.sm,
        children: [
          Expanded(
            child: ValueListenableBuilder(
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
                    borderSide: const BorderSide(
                      color: Palette.green,
                      width: 2,
                    ),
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
          ),
          IdentifyButton(widget.identify),
        ],
      ),
      body: RequestView<PlantList>(
        key: ValueKey((lang, query)),
        load: () => widget.catalog.explore(lang, query),
        loading: const PlantGridSkeleton(count: 4),
        content: (data) => _Matches(
          data,
          widget.open,
          resetSearch: query.isNotEmpty ? clear : null,
        ),
      ),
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
            ReviewNotice(data.plants),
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
  const TraitSearch({
    super.key,
    required this.bar,
    required this.catalog,
    required this.open,
  });
  final Widget bar;
  final Catalog catalog;
  final ValueChanged<Plant> open;
  @override
  State<TraitSearch> createState() => _TraitSearchState();
}

class _TraitSearchState extends State<TraitSearch> {
  final selected = <String, String>{};
  bool results = false;

  void choose(String trait, String value) => setState(() {
    if (selected[trait] == value) {
      selected.remove(trait);
    } else {
      selected[trait] = value;
    }
  });

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final lang = s.localeName;
    return LandPage(
      land: landOf(selected['habitat'] ?? 'coasts'),
      bar: widget.bar,
      title: results ? s.results : s.byTrait,
      note: results ? null : Text(s.optional),
      body: RequestView<List<TraitOption>>(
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
          return results ? found(options, active) : form(options, active);
        },
      ),
    );
  }

  Widget found(List<TraitOption> options, Map<String, String> active) {
    final s = Strings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: [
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
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => setState(() => results = false),
              icon: const Icon(Icons.tune, size: 20),
              label: Text(s.editFilters),
            ),
          ],
        ),
        RequestView<PlantList>(
          key: ValueKey(Uri(queryParameters: active).query),
          load: () => widget.catalog.searchTraits(s.localeName, active),
          loading: const PlantGridSkeleton(count: 4),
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

  Widget form(List<TraitOption> options, Map<String, String> active) {
    final s = Strings.of(context);
    final habitat = options.where((o) => o.code == 'habitat').firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.xl,
      children: [
        if (habitat != null)
          _TraitGroup(
            habitat.label,
            LandTiles(
              names: habitat.values,
              selected: active['habitat'] ?? '',
              select: (land) => choose('habitat', land),
            ),
          ),
        LayoutBuilder(
          builder: (context, box) => CardRows(
            [
              for (final option in options)
                if (option != habitat)
                  _TraitGroup(
                    option.label,
                    _TraitChips(
                      option.values,
                      selected: active[option.code],
                      select: (value) => choose(option.code, value),
                    ),
                  ),
            ],
            gap: Space.xl,
            columns:
                box.maxWidth >= 620 &&
                    MediaQuery.textScalerOf(context).scale(16) <= 22
                ? 2
                : 1,
          ),
        ),
        Row(
          spacing: Space.sm,
          children: [
            Expanded(
              child: Builder(
                builder: (context) => FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 56),
                  ),
                  onPressed: () {
                    setState(() => results = true);
                    Scrollable.of(context).position.jumpTo(0);
                  },
                  icon: const Icon(Icons.search),
                  label: Text(s.showResults),
                ),
              ),
            ),
            ActionLink(
              s.clear,
              active.isEmpty ? null : () => setState(selected.clear),
            ),
          ],
        ),
      ],
    );
  }
}

class _TraitGroup extends StatelessWidget {
  const _TraitGroup(this.title, this.choices);
  final String title;
  final Widget choices;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.md,
    children: [PageHeading(title), choices],
  );
}

class _TraitChips extends StatelessWidget {
  const _TraitChips(
    this.values, {
    required this.selected,
    required this.select,
  });
  final Map<String, String> values;
  final String? selected;
  final ValueChanged<String> select;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.sm,
    runSpacing: Space.sm,
    children: [
      for (final MapEntry(key: value, value: label) in values.entries)
        ChoiceChip(
          label: Text(label),
          showCheckmark: true,
          checkmarkColor: Palette.white,
          selectedColor: Palette.green,
          backgroundColor: Palette.white,
          side: BorderSide(
            color: value == selected ? Palette.green : Palette.sage,
          ),
          shape: const StadiumBorder(),
          labelStyle: Theme.of(context).textTheme.titleMedium!.copyWith(
            color: value == selected ? Palette.white : Palette.ink,
          ),
          padding: const EdgeInsets.all(Space.sm),
          selected: value == selected,
          onSelected: (_) => select(value),
        ),
    ],
  );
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
