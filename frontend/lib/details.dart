import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:url_launcher/link.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'land_page.dart';
import 'lands.dart';
import 'seasons.dart';
import 'theme.dart';

class PlantPage extends StatelessWidget {
  const PlantPage({
    super.key,
    required this.catalog,
    required this.plant,
    required this.openLand,
    required this.toggle,
  });
  final Catalog catalog;
  final Plant plant;
  final ValueChanged<String> openLand;
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) {
    final lang = Strings.of(context).localeName;
    return Scaffold(
      body: RequestView<PlantDetails>(
        key: ValueKey(lang),
        load: () => catalog.details(lang, plant.id),
        status: (status) => page(context, plant, status),
        content: (d) => page(context, d.plant, body(context, d), details: d),
      ),
    );
  }

  Widget page(
    BuildContext context,
    Plant shown,
    Widget body, {
    PlantDetails? details,
  }) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    final fullName = shown.commonName ?? shown.scientificName;
    final [name, ...otherNames] = fullName.split(' (');
    return LandPage(
      land: landOf(plant.habitats.firstOrNull),
      toggle: toggle,
      share: 0.66,
      grand: true,
      maxWidth: Space.maxWidth,
      photo: PlantPhoto(
        fill: true,
        large: true,
        url: details?.images.firstOrNull?.url ?? shown.imageUrl,
        label: fullName,
      ),
      title: name,
      note: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final other in otherNames)
            Text(
              other.replaceAll(')', ''),
              style: t.titleLarge!.copyWith(color: Palette.white),
            ),
          if (shown.commonName != null)
            Text(
              shown.scientificName,
              textDirection: TextDirection.ltr,
              style: t.titleLarge!.copyWith(
                fontFamily: 'Inter',
                fontStyle: FontStyle.italic,
                color: Palette.yellow,
              ),
            ),
          if (details?.family case final String family)
            Text('${s.family}: $family'),
        ],
      ),
      body: body,
    );
  }

  Widget body(BuildContext context, PlantDetails d) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.xxl,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.md,
          children: [
            Text(
              d.description ?? s.noDescription,
              style: t.bodyLarge!.copyWith(fontSize: 18, color: Palette.ink),
            ),
            _Review(d),
          ],
        ),
        if (d.toxicity case final String toxicity) _Toxicity(toxicity),
        RequestView<List<TraitOption>>(
          load: () => catalog.traits(s.localeName, plant.id),
          content: (traits) => _Traits(traits, openLand: openLand),
        ),
        if (d.habitat case final String habitat)
          _Section(s.habitat, Text(habitat)),
        if (d.seasons.isNotEmpty) _Section(s.season, Seasons(d.seasons)),
        if (d.uses case final String uses) _Section(s.uses, Text(uses)),
        if (d.care case final String care) _Section(s.care, Text(care)),
        Column(
          children: [
            if (d.regions.isNotEmpty)
              _Record(
                s.distribution,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Space.md,
                  children: [
                    Text(s.regionNote),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [
                        for (final region in d.regions)
                          Chip(
                            label: Text(region),
                            backgroundColor: Palette.ivory,
                            side: const BorderSide(color: Palette.sage),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            if (d.sources.isNotEmpty)
              _Record(s.sources, expanded: true, child: _Sources(d.sources)),
            if (d.images.firstOrNull case final Photo photo)
              _Record(
                s.photoCredit,
                expanded: true,
                child: _PhotoCredit(photo),
              ),
          ],
        ),
      ],
    );
  }
}

class _Review extends StatelessWidget {
  const _Review(this.data);
  final PlantDetails data;

  @override
  Widget build(BuildContext context) {
    if ((data.plant.status, data.reviewer, data.reviewedOn) case (
      ReviewStatus.approved,
      final String reviewer,
      final DateTime date,
    )) {
      return SmallNote(
        Icons.verified_outlined,
        Strings.of(context).reviewed(
          reviewer,
          MaterialLocalizations.of(context).formatShortDate(date),
        ),
      );
    }
    return ReviewNotice([data.plant]);
  }
}

class _Toxicity extends StatelessWidget {
  const _Toxicity(this.warning);
  final String warning;

  @override
  Widget build(BuildContext context) => Panel(
    color: Palette.butter,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.md,
      children: [
        const Icon(Icons.info_outline, color: Palette.ink, size: 28),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeading(Strings.of(context).toxicity),
              Text(
                warning,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge!.copyWith(color: Palette.ink),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Traits extends StatelessWidget {
  const _Traits(this.traits, {required this.openLand});
  final List<TraitOption> traits;
  final ValueChanged<String> openLand;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    final habitat = traits
        .where((trait) => trait.code == 'habitat')
        .firstOrNull;
    final large = MediaQuery.textScalerOf(context).scale(16) > 22;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.xxl,
      children: [
        CardRows(
          [
            for (final trait in traits)
              if (trait != habitat)
                MergeSemantics(
                  child: Container(
                    padding: const EdgeInsets.only(top: Space.md),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: Palette.green, width: 2),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(trait.label, style: t.bodyMedium),
                        Text(
                          trait.values.values.join(s.comma),
                          style: t.titleLarge,
                        ),
                      ],
                    ),
                  ),
                ),
          ],
          columns: large ? 1 : 2,
          gap: Space.lg,
        ),
        if (habitat != null)
          _Section(
            habitat.label,
            LandTiles(names: habitat.values, select: openLand),
          ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.child);
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.sm,
    children: [
      PageHeading(title),
      DefaultTextStyle(
        style: Theme.of(context).textTheme.bodyLarge!,
        child: child,
      ),
    ],
  );
}

class _Record extends StatelessWidget {
  const _Record(this.title, {required this.child, this.expanded = false});
  final String title;
  final Widget child;
  final bool expanded;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    initiallyExpanded: expanded,
    shape: const Border(top: BorderSide(color: Palette.sage)),
    collapsedShape: const Border(top: BorderSide(color: Palette.sage)),
    iconColor: Palette.green,
    collapsedIconColor: Palette.green,
    tilePadding: EdgeInsets.zero,
    title: PageHeading(title),
    childrenPadding: const EdgeInsets.only(bottom: Space.xl),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DefaultTextStyle(
        style: Theme.of(context).textTheme.bodyLarge!,
        child: child,
      ),
    ],
  );
}

class _Sources extends StatelessWidget {
  const _Sources(this.sources);
  final List<Source> sources;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final factLabels = {
      'common_name': s.commonName,
      'family': s.family,
      'description': s.description,
      'native_habitat': s.habitat,
      'care_instructions': s.care,
      'toxicity_information': s.toxicity,
      'plant_type': s.plantType,
      'leaf_shape': s.leafShape,
      'leaf_color': s.leafColor,
      'flower_color': s.flowerColor,
      'habitat': s.landscape,
      'seasons': s.season,
      'uses': s.uses,
    };
    final titles = {for (final source in sources) source.url: source.title};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.sm,
      children: [
        for (final MapEntry(key: url, value: title) in titles.entries)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ExternalLink(title, url),
              Text(
                [
                  for (final source in sources)
                    if (source.url == url) ?factLabels[source.fact],
                ].join(s.comma),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
      ],
    );
  }
}

class _PhotoCredit extends StatelessWidget {
  const _PhotoCredit(this.photo);
  final Photo photo;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final credit = photo.credit == 'Resized and cropped'
        ? s.resizedAndCropped
        : photo.credit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (photo.photographer case final String name)
          Text(s.photographer(name)),
        if (photo.license case final String license) Text(s.license(license)),
        if (credit != null)
          SelectableText(
            credit,
            textDirection: _directionOf(credit),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (photo.source case final Uri source)
          _ExternalLink(s.originalPhoto, source),
      ],
    );
  }
}

TextDirection _directionOf(String text) =>
    Bidi.detectRtlDirectionality(text) ? TextDirection.rtl : TextDirection.ltr;

class _ExternalLink extends StatelessWidget {
  const _ExternalLink(this.label, this.url);
  final String label;
  final Uri url;

  @override
  Widget build(BuildContext context) => Link(
    uri: url,
    target: LinkTarget.blank,
    builder: (context, follow) => TextButton.icon(
      onPressed: follow,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: Space.xs),
      ),
      iconAlignment: IconAlignment.end,
      icon: const Icon(Icons.open_in_new, size: 16),
      label: Text(label, textDirection: _directionOf(label)),
    ),
  );
}
