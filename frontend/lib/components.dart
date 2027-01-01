import 'package:flutter/material.dart';
import 'catalog.dart';
import 'l10n/generated/strings.dart';
import 'photo_tile.dart';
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

class LanguageButton extends StatelessWidget {
  const LanguageButton(this.toggle, {super.key});
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: Strings.of(context).localeName == 'ar' ? 'English' : 'العربية',
    style: roundButton,
    onPressed: toggle,
    icon: const Icon(Icons.translate, size: 20),
  );
}

class PageHeading extends StatelessWidget {
  const PageHeading(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(title, style: landTitle(22).copyWith(color: Palette.ink)),
  );
}

EdgeInsets keyboardScrollPadding(BuildContext context) =>
    const EdgeInsets.all(20) + MediaQuery.viewInsetsOf(context);

class PlantSearch extends StatelessWidget {
  const PlantSearch({super.key, required this.search});
  final ValueChanged<String> search;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Space.radius),
      borderSide: BorderSide(color: color, width: 2),
    );
    return TextField(
      textInputAction: TextInputAction.search,
      onSubmitted: search,
      scrollPadding: keyboardScrollPadding(context),
      decoration: InputDecoration(
        hintText: Strings.of(context).search,
        hintStyle: Theme.of(context).textTheme.bodyLarge,
        hintMaxLines: 2,
        filled: true,
        fillColor: Palette.white,
        contentPadding: const EdgeInsets.symmetric(vertical: Space.lg),
        enabledBorder: border(Palette.white),
        focusedBorder: border(Palette.green),
        prefixIcon: const Icon(Icons.search, color: Palette.green),
      ),
    );
  }
}

class IdentifyButton extends StatelessWidget {
  const IdentifyButton(this.open, {super.key});
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: Strings.of(context).identify,
    onPressed: open,
    style: IconButton.styleFrom(
      minimumSize: const Size.square(56),
      backgroundColor: Palette.butter,
      foregroundColor: Palette.green,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Space.radius),
      ),
    ),
    icon: const Icon(Icons.photo_camera_outlined),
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

typedef _Tiles = ({int columns, double gap, double height});

_Tiles _tiles(BuildContext context, double width, int count) {
  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
  final gap = width < 380 ? Space.sm : Space.lg;
  final columns = width >= 960 * scale
      ? 4
      : width >= 620 * scale
      ? 3
      : count > 1 && width >= 280 * scale
      ? 2
      : 1;
  final tileWidth = (width - gap * (columns - 1)) / columns;
  final height = columns == 1 ? 220.0 : tileWidth * 1.3;
  return (columns: columns, gap: gap, height: height);
}

class PlantGrid extends StatelessWidget {
  const PlantGrid(this.plants, {super.key, required this.open});
  final List<Plant> plants;
  final ValueChanged<Plant> open;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final tiles = _tiles(context, box.maxWidth, plants.length);
      return CardRows(
        [
          for (final plant in plants)
            PlantCard(plant, open: open, height: tiles.height),
        ],
        columns: tiles.columns,
        gap: tiles.gap,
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
        final tiles = _tiles(context, box.maxWidth, count);
        return CardRows(
          [
            for (var i = 0; i < count; i++)
              Container(
                height: tiles.height,
                decoration: BoxDecoration(
                  color: Palette.sage,
                  borderRadius: BorderRadius.circular(Space.radius),
                ),
              ),
          ],
          columns: tiles.columns,
          gap: tiles.gap,
        );
      },
    ),
  );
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
    required this.height,
  });
  final ValueChanged<Plant> open;
  final Plant plant;
  final double height;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(
      context,
    ).textTheme.bodySmall!.copyWith(color: Palette.white);
    return PhotoTile(
      photo: PlantPhoto(url: plant.imageUrl, fill: true),
      height: height,
      name: plant.commonName ?? plant.scientificName,
      notes: [
        if (plant.englishName case final String english
            when english != plant.commonName)
          LatinText(english, style: small),
        if (plant.commonName != null)
          LatinText(
            plant.scientificName,
            style: small.copyWith(
              fontFamily: 'Inter',
              fontStyle: FontStyle.italic,
            ),
          ),
      ],
      onTap: () => open(plant),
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
        mainAxisSize: MainAxisSize.min,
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
    this.status,
  });
  final Widget? loading;
  final Widget Function(Widget)? status;
  final Future<T> Function() load;
  final Widget Function(T) content;
  @override
  State<RequestView<T>> createState() => _RequestViewState<T>();
}

class _RequestViewState<T extends Object> extends State<RequestView<T>> {
  late Future<T> request = widget.load();

  Widget framed(Widget message) => widget.status?.call(message) ?? message;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return FutureBuilder<T>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return widget.loading ??
              framed(CatalogStatus(s.loadingData, loading: true));
        }
        if (snapshot.hasError) {
          final missing = snapshot.error is PlantNotFound;
          return framed(
            CatalogStatus(
              missing ? s.notFound : s.loadError,
              icon: missing ? Icons.search_off : Icons.cloud_off_outlined,
              action: () => setState(() {
                request = widget.load();
              }),
            ),
          );
        }
        return widget.content(snapshot.requireData);
      },
    );
  }
}
