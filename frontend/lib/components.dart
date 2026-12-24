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
      borderRadius: BorderRadius.circular(Space.radius),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : Semantics(
              button: true,
              child: InkWell(onTap: onTap, child: content),
            ),
    );
  }
}

class ActionLink extends StatelessWidget {
  const ActionLink(this.label, this.onTap, {super.key, this.arrow = false});
  final String label;
  final VoidCallback onTap;
  final bool arrow;
  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: Space.xs),
    ),
    onPressed: onTap,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(label)),
        if (arrow) ...[
          const SizedBox(width: Space.xs),
          const Icon(Icons.arrow_forward, size: 18),
        ],
      ],
    ),
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, this.action, {super.key});
  final String title;
  final Widget action;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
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

class Pair extends StatelessWidget {
  const Pair(this.items, {super.key});
  final List<Widget> items;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 270 ||
          (box.maxWidth < 450 &&
              MediaQuery.textScalerOf(context).scale(16) > 22)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.sm,
          children: items,
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.sm,
          children: [
            for (final item in items) Expanded(child: item),
            if (items.length == 1) const Spacer(),
          ],
        ),
      );
    },
  );
}

class PlantCard extends StatelessWidget {
  const PlantCard(this.plant, {super.key, required this.open});
  final ValueChanged<Plant> open;
  final Plant plant;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final common = plant.commonName?.trim();
    return Panel(
      onTap: () => open(plant),
      padding: Space.sm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PlantPhoto(),
          const SizedBox(height: Space.sm),
          if (common != null && common.isNotEmpty)
            Text(common, style: t.titleMedium),
          Text(
            plant.scientificName,
            textDirection: TextDirection.ltr,
            style: t.bodySmall!.copyWith(
              fontStyle: FontStyle.italic,
              fontFamily: 'Inter',
            ),
          ),
        ],
      ),
    );
  }
}

class PlantPhoto extends StatelessWidget {
  const PlantPhoto({super.key, this.url, this.large = false});
  final String? url;
  final bool large;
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
    return AspectRatio(
      aspectRatio: large ? 1.7 : 1.25,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: url == null
            ? placeholder
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

/// Key each request by its language and inputs so late responses stay isolated.
class RequestView<T extends Object> extends StatefulWidget {
  const RequestView({super.key, required this.load, required this.content});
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
          return Padding(
            padding: const EdgeInsets.all(Space.xxl),
            child: Center(
              child: CircularProgressIndicator(semanticsLabel: s.loading),
            ),
          );
        }
        if (snapshot.hasError) {
          return Panel(
            child: Column(
              children: [
                Text(
                  snapshot.error is PlantNotFound ? s.notFound : s.loadError,
                ),
                ActionLink(
                  s.retry,
                  () => setState(() {
                    request = widget.load();
                  }),
                ),
              ],
            ),
          );
        }
        return widget.content(snapshot.requireData);
      },
    );
  }
}
