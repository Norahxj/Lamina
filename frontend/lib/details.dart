import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:url_launcher/link.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'seasons.dart';
import 'theme.dart';

class PlantPage extends StatelessWidget {
  const PlantPage({
    super.key,
    required this.catalog,
    required this.id,
    required this.toggle,
  });
  final Catalog catalog;
  final String id;
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final lang = s.localeName;
    final gutter = MediaQuery.sizeOf(context).width >= 680
        ? Space.xl
        : Space.lg;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Space.maxWidth),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: gutter - Space.sm,
                    vertical: Space.xs,
                  ),
                  child: Row(
                    children: [
                      const BackButton(),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            s.details,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: lang == 'ar' ? 'English' : 'العربية',
                        icon: const Icon(Icons.translate),
                        onPressed: toggle,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      gutter,
                      Space.md,
                      gutter,
                      Space.xxl,
                    ),
                    children: [
                      RequestView<PlantDetails>(
                        key: ValueKey(lang),
                        load: () => catalog.details(lang, id),
                        content: (d) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _Overview(d),
                            const SizedBox(height: Space.xl),
                            RequestView<List<Trait>>(
                              load: () => catalog.traits(lang, id),
                              content: (traits) => traits.isEmpty
                                  ? const SizedBox.shrink()
                                  : _Section(
                                      Icons.tune,
                                      s.traits,
                                      expanded: true,
                                      child: _TraitRows(traits),
                                    ),
                            ),
                            if (d.toxicity case final String toxicity)
                              _Section(
                                Icons.info_outline,
                                s.toxicity,
                                expanded: true,
                                child: Text(toxicity),
                              ),
                            if (d.regions.isNotEmpty)
                              _Section(
                                Icons.location_on_outlined,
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
                                            side: const BorderSide(
                                              color: Palette.sage,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            if (d.seasons.isNotEmpty)
                              _Section(
                                Icons.calendar_month_outlined,
                                s.season,
                                expanded: true,
                                child: Seasons(d.seasons),
                              ),
                            if (d.uses case final String uses)
                              _Section(
                                Icons.yard_outlined,
                                s.uses,
                                expanded: true,
                                child: Text(uses),
                              ),
                            if (d.habitat case final String habitat)
                              _Section(
                                Icons.landscape_outlined,
                                s.habitat,
                                child: Text(habitat),
                              ),
                            if (d.care case final String care)
                              _Section(
                                Icons.water_drop_outlined,
                                s.care,
                                child: Text(care),
                              ),
                            if (d.sources.isNotEmpty)
                              _Section(
                                Icons.link,
                                s.sources,
                                expanded: true,
                                child: _Sources(d.sources),
                              ),
                            if (d.images.firstOrNull case final Photo photo)
                              _Section(
                                Icons.photo_camera_outlined,
                                s.photoCredit,
                                expanded: true,
                                child: _PhotoCredit(photo),
                              ),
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

class _Overview extends StatelessWidget {
  const _Overview(this.data);
  final PlantDetails data;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    final photo = PlantPhoto(
      large: true,
      url: data.images.firstOrNull?.url,
      label: data.plant.commonName ?? data.plant.scientificName,
    );
    final names = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (data.plant.commonName case final String name)
          Text(name, style: t.headlineSmall),
        const SizedBox(height: Space.xs),
        Text(
          data.plant.scientificName,
          textDirection: TextDirection.ltr,
          style: t.titleLarge!.copyWith(
            fontFamily: 'Inter',
            fontStyle: FontStyle.italic,
            color: Palette.green,
          ),
        ),
        if (data.family case final String family) ...[
          const SizedBox(height: Space.sm),
          Text('${s.family}: $family', style: t.bodyLarge),
        ],
        const SizedBox(height: Space.lg),
        if ((data.plant.status, data.reviewer, data.reviewedOn) case (
          ReviewStatus.approved,
          final String reviewer,
          final DateTime date,
        ))
          SmallNote(
            Icons.verified_outlined,
            s.reviewed(
              reviewer,
              MaterialLocalizations.of(context).formatShortDate(date),
            ),
          )
        else
          ReviewNotice([data.plant]),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth < 580 ||
                MediaQuery.textScalerOf(context).scale(16) > 22) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.lg,
                children: [photo, names],
              );
            }
            return Row(
              spacing: Space.xl,
              children: [
                Expanded(child: photo),
                Expanded(child: names),
              ],
            );
          },
        ),
        Text(
          data.description ?? s.noDescription,
          style: data.description == null ? t.bodyMedium : t.bodyLarge,
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(
    this.icon,
    this.title, {
    required this.child,
    this.expanded = false,
  });
  final IconData icon;
  final String title;
  final Widget child;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Panel(
        padding: 0,
        child: ExpansionTile(
          initiallyExpanded: expanded,
          shape: const Border(),
          collapsedShape: const Border(),
          iconColor: Palette.green,
          collapsedIconColor: Palette.green,
          tilePadding: const EdgeInsets.symmetric(
            horizontal: Space.lg,
            vertical: Space.xs,
          ),
          leading: Icon(icon, color: Palette.green),
          title: Text(title, style: t.titleMedium),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [DefaultTextStyle(style: t.bodyLarge!, child: child)],
        ),
      ),
    );
  }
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
                ].join(s.localeName == 'ar' ? '، ' : ', '),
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

class _TraitRows extends StatelessWidget {
  const _TraitRows(this.traits);
  final List<Trait> traits;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        for (final trait in traits) ...[
          const Divider(color: Palette.sage, height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: MergeSemantics(
              child: Row(
                spacing: Space.md,
                children: [
                  Expanded(child: Text(trait.label, style: t.bodyMedium)),
                  Expanded(
                    child: Text(
                      trait.value,
                      textAlign: TextAlign.end,
                      style: t.titleMedium!.copyWith(color: Palette.green),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
