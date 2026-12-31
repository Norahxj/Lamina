import 'package:flutter/material.dart';
import 'catalog.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.color = Palette.white,
    this.onTap,
    this.padding = Space.lg,
  });
  final Widget child;
  final Color color;
  final VoidCallback? onTap;
  final double padding;
  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: EdgeInsets.all(padding), child: child);
    return Material(
      color: color,
      elevation: onTap == null ? 0 : 1,
      shadowColor: Palette.ink.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(Space.radius),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : Semantics(
              button: true,
              child: InkWell(
                onTap: onTap,
                focusColor: Palette.green.withValues(alpha: 0.21),
                child: content,
              ),
            ),
    );
  }
}

class ActionLink extends StatelessWidget {
  const ActionLink(this.label, this.onTap, {super.key});
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
    ),
    onPressed: onTap,
    child: Text(label),
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, this.action, {super.key, this.style});
  final String title;
  final TextStyle? style;
  final Widget action;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: Space.sm,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: style ?? Theme.of(context).textTheme.titleLarge,
        ),
      ),
      action,
    ],
  );
}

class PlantSearch extends StatelessWidget {
  const PlantSearch({super.key, required this.open});
  final VoidCallback open;
  @override
  Widget build(BuildContext context) => Panel(
    onTap: open,
    child: Row(
      children: [
        const Icon(Icons.search, color: Palette.green),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Text(
            Strings.of(context).search,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    ),
  );
}

/// Equal-height rows that grow with their text and keep the last card aligned.
class CardRows extends StatelessWidget {
  const CardRows(
    this.items, {
    super.key,
    this.columns = 2,
    this.gap = Space.md,
  });
  final List<Widget> items;
  final int columns;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        for (var i = 0; i < items.length; i += columns)
          if (columns == 1)
            items[i]
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  for (var j = i; j < i + columns; j++)
                    if (j < items.length)
                      Expanded(child: items[j])
                    else
                      const Spacer(),
                ],
              ),
            ),
      ],
    );
  }
}

int _gridColumns(BuildContext context, double width, int count) {
  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
  if (width < 280 * scale) return 1;
  return count >= 3 && width >= 620 * scale ? 3 : 2;
}

class PlantGrid extends StatelessWidget {
  const PlantGrid(this.plants, {super.key, required this.open});
  final List<Plant> plants;
  final ValueChanged<Plant> open;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = plants.length == 1
          ? 1
          : _gridColumns(context, box.maxWidth, plants.length);
      return CardRows(
        [
          for (final plant in plants)
            PlantCard(plant, open: open, horizontal: columns == 1),
        ],
        columns: columns,
        gap: box.maxWidth < 380 ? Space.sm : Space.lg,
      );
    },
  );
}

class PlantGridSkeleton extends StatelessWidget {
  const PlantGridSkeleton({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: Strings.of(context).loading,
    child: LayoutBuilder(
      builder: (context, box) {
        final columns = _gridColumns(context, box.maxWidth, count);
        return CardRows(
          [
            for (var i = 0; i < count; i++)
              _SkeletonCard(horizontal: columns == 1),
          ],
          columns: columns,
          gap: box.maxWidth < 380 ? Space.sm : Space.lg,
        );
      },
    ),
  );
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({required this.horizontal});
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    Widget block(double height, double radius) => Container(
      height: height,
      decoration: BoxDecoration(
        color: Palette.sage,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    Widget line(double height, double widthFactor) => FractionallySizedBox(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: widthFactor,
      child: block(height, 4),
    );
    if (horizontal) {
      return Panel(
        padding: Space.md,
        child: Row(
          spacing: Space.md,
          children: [
            SizedBox(width: 88, child: block(88, 12)),
            Expanded(
              child: Column(
                spacing: Space.md,
                children: [line(16, 0.5), line(12, 0.75)],
              ),
            ),
          ],
        ),
      );
    }
    return Panel(
      padding: Space.sm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.md,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 162),
            child: AspectRatio(aspectRatio: 1.25, child: block(0, 12)),
          ),
          line(16, 0.5),
          line(12, 0.75),
        ],
      ),
    );
  }
}

class LatinText extends StatelessWidget {
  const LatinText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textDirection: TextDirection.ltr,
    textAlign: Directionality.of(context) == TextDirection.rtl
        ? TextAlign.right
        : TextAlign.left,
    style: style ?? Theme.of(context).textTheme.bodyMedium,
  );
}

class PlantCard extends StatelessWidget {
  const PlantCard(
    this.plant, {
    super.key,
    required this.open,
    this.horizontal = false,
  });
  final ValueChanged<Plant> open;
  final Plant plant;
  final bool horizontal;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final names = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.xs,
      children: [
        if (plant.commonName case final String common)
          Text(common, style: horizontal ? t.titleLarge : t.titleMedium),
        if (plant.englishName case final String english
            when english != plant.commonName)
          LatinText(english),
        Text(
          plant.scientificName,
          textDirection: TextDirection.ltr,
          textAlign: Directionality.of(context) == TextDirection.rtl
              ? TextAlign.right
              : TextAlign.left,
          style: (horizontal ? t.bodyMedium : t.bodySmall)!.copyWith(
            fontStyle: FontStyle.italic,
            fontFamily: 'Inter',
          ),
        ),
      ],
    );
    return Panel(
      onTap: () => open(plant),
      padding: horizontal ? Space.md : Space.sm,
      child: horizontal
          ? Row(
              spacing: Space.md,
              children: [
                SizedBox.square(
                  dimension: 88,
                  child: PlantPhoto(url: plant.imageUrl),
                ),
                Expanded(child: names),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: Palette.green,
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PlantPhoto(url: plant.imageUrl),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                  child: names,
                ),
              ],
            ),
    );
  }
}

class SmallNote extends StatelessWidget {
  const SmallNote(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: Palette.muted),
      const SizedBox(width: Space.xs),
      Flexible(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}

class ReviewNotice extends StatelessWidget {
  const ReviewNotice(this.plants, {super.key});
  final List<Plant> plants;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final statuses = {for (final plant in plants) plant.status};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.xs,
      children: [
        if (statuses.contains(ReviewStatus.sourced))
          SmallNote(Icons.info_outline, s.sourced),
        if (statuses.contains(ReviewStatus.demo))
          SmallNote(Icons.info_outline, s.demo),
      ],
    );
  }
}

class CatalogStatus extends StatelessWidget {
  const CatalogStatus(
    this.message, {
    super.key,
    this.loading = false,
    this.icon = Icons.eco_outlined,
    this.action,
    this.label,
  });
  final String message;
  final bool loading;
  final IconData icon;
  final VoidCallback? action;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Panel(
      child: Column(
        spacing: Space.sm,
        children: [
          if (loading)
            const SizedBox.square(
              dimension: 26,
              child: CircularProgressIndicator(strokeWidth: 3),
            )
          else
            Icon(icon, color: Palette.green, size: 32),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (action != null)
            ActionLink(label ?? Strings.of(context).retry, action!),
        ],
      ),
    ),
  );
}

class PlantPhoto extends StatelessWidget {
  const PlantPhoto({
    super.key,
    this.url,
    this.label,
    this.large = false,
    this.fill = false,
  });
  final String? label;
  final String? url;
  final bool large;
  final bool fill;
  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Palette.sage,
      child: Icon(
        Icons.eco_outlined,
        size: large ? 72 : 44,
        color: Palette.green,
        semanticLabel: Strings.of(context).noPhoto,
      ),
    );
    final photo = url == null
        ? placeholder
        : ColoredBox(
            color: Palette.sage,
            child: Image.network(
              large ? url! : url!.replaceFirst('/photos/', '/photos/small/'),
              fit: BoxFit.cover,
              semanticLabel: label,
              excludeFromSemantics: label == null,
              errorBuilder: (_, _, _) => placeholder,
            ),
          );
    if (fill) return photo;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: large ? 252 : 162),
      child: AspectRatio(
        aspectRatio: large ? 1.7 : 1.25,
        child: ClipRRect(borderRadius: BorderRadius.circular(12), child: photo),
      ),
    );
  }
}

/// Key each request by its language and inputs so late responses stay isolated.
class RequestView<T extends Object> extends StatefulWidget {
  const RequestView({
    super.key,
    required this.load,
    required this.content,
    this.loading,
  });
  final Widget? loading;
  final Future<T> Function() load;
  final Widget Function(T) content;
  @override
  State<RequestView<T>> createState() => _RequestViewState<T>();
}

class _RequestViewState<T extends Object> extends State<RequestView<T>> {
  late Future<T> request = widget.load();
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return FutureBuilder<T>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return widget.loading ?? CatalogStatus(s.loadingData, loading: true);
        }
        if (snapshot.hasError) {
          final missing = snapshot.error is PlantNotFound;
          return CatalogStatus(
            missing ? s.notFound : s.loadError,
            icon: missing ? Icons.search_off : Icons.cloud_off_outlined,
            action: () => setState(() {
              request = widget.load();
            }),
          );
        }
        return widget.content(snapshot.requireData);
      },
    );
  }
}
