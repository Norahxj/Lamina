import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/link.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'land_strip.dart';
import 'lands.dart';
import 'theme.dart';

enum PageTab { home, explore, traits, learn }

class Home extends StatefulWidget {
  const Home({
    super.key,
    required this.header,
    required this.plants,
    required this.retry,
    required this.search,
    required this.identify,
    required this.open,
    required this.openLand,
  });
  final Widget header;
  final Future<List<Plant>> plants;
  final VoidCallback retry;
  final VoidCallback search;
  final VoidCallback identify;
  final ValueChanged<Plant> open;
  final ValueChanged<String> openLand;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  static const _headerHeight = 72.0;
  final scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void go(double offset) {
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(offset);
      return;
    }
    scroll.animateTo(
      offset,
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final s = Strings.of(context);
      final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final minimum = box.maxWidth < 360 ? 600 : 560;
      final height = math.max(box.maxHeight, minimum * textScale);
      double position() =>
          scroll.hasClients ? (scroll.offset / height).clamp(0, 4) : 0;
      return FutureBuilder<List<Plant>>(
        future: widget.plants,
        builder: (context, snapshot) => FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Stack(
            children: [
              _FocusOrder(
                2,
                child: SingleChildScrollView(
                  controller: scroll,
                  child: SizedBox(
                    height: height * lands.length,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final (i, land) in lands.indexed)
                          Positioned(
                            top: height * i - RidgeClipper.height,
                            height: height + RidgeClipper.height,
                            left: 0,
                            right: 0,
                            child: _Scene(
                              land: land,
                              scroll: scroll,
                              position: () => position() - i,
                              height: height,
                              overflow: height - box.maxHeight,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  top: RidgeClipper.height + _headerHeight,
                                  bottom:
                                      LandStrip.height(context) +
                                      (box.maxHeight < 640
                                          ? Space.sm
                                          : Space.xxl),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (i == 0)
                                      _Question(
                                        search: widget.search,
                                        identify: widget.identify,
                                      ),
                                    const Spacer(),
                                    Focus(
                                      canRequestFocus: false,
                                      includeSemantics: false,
                                      skipTraversal: true,
                                      onFocusChange: (focused) {
                                        if (focused) {
                                          go(height * (i + 1) - box.maxHeight);
                                        }
                                      },
                                      child: _LandDetails(
                                        land,
                                        plants: _Plants(
                                          snapshot,
                                          land.habitat,
                                          retry: widget.retry,
                                          open: widget.open,
                                          openLand: widget.openLand,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.lg,
                      vertical: Space.sm,
                    ),
                    child: _FocusOrder(1, child: widget.header),
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: _FocusOrder(
                  3,
                  child: LandStrip(
                    names: [
                      for (final land in lands) landText(s, land.habitat).name,
                    ],
                    scroll: scroll,
                    position: position,
                    select: (i) => go(height * i),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _FocusOrder extends StatelessWidget {
  const _FocusOrder(this.order, {required this.child});
  final double order;
  final Widget child;

  @override
  Widget build(BuildContext context) => FocusTraversalOrder(
    order: NumericFocusOrder(order),
    child: FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: child,
    ),
  );
}

class _Scene extends StatelessWidget {
  const _Scene({
    required this.land,
    required this.scroll,
    required this.position,
    required this.height,
    required this.overflow,
    required this.child,
  });
  final Land land;
  final Listenable scroll;
  final double Function() position;
  final double height;
  final double overflow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: scroll,
      child: child,
      builder: (context, child) {
        final position = this.position();
        if (position <= -1.1) return const SizedBox();
        final covered = math.max(0.0, position * height - overflow);
        final waiting = 44 * (-position).clamp(0.0, 1.0);
        return Transform.translate(
          offset: Offset(0, covered + waiting),
          child: Visibility.maintain(
            visible: position < 1.2,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipPath(
                  clipper: RidgeClipper(land),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: land.color),
                      Transform.scale(
                        scale: still ? 1 : 1 + 0.12 * position.abs(),
                        child: Image.asset(
                          'assets/lands/${land.habitat}.webp',
                          fit: BoxFit.cover,
                          alignment: land.focus,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0, 0.18, 0.34, 0.42, 0.82],
                            colors: [
                              Color(0xaa14160F),
                              Color(0x6614160F),
                              Color(0x1a14160F),
                              Color(0x1a14160F),
                              Color(0xd014160F),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                child!,
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({required this.search, required this.identify});
  final VoidCallback search;
  final VoidCallback identify;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final width = MediaQuery.sizeOf(context).width;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.sm,
        children: [
          Semantics(
            header: true,
            child: Text(
              s.welcome,
              textScaler: MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.3),
              style: landTitle(width < 360 ? 20 : math.min(width * 0.066, 40)),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Row(
              spacing: Space.sm,
              children: [
                Expanded(child: PlantSearch(open: search)),
                IconButton.filled(
                  tooltip: s.identify,
                  onPressed: identify,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(56),
                    backgroundColor: Palette.green,
                    foregroundColor: Palette.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Space.radius),
                    ),
                  ),
                  icon: const Icon(Icons.photo_camera_outlined),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LandDetails extends StatelessWidget {
  const _LandDetails(this.land, {required this.plants});
  final Land land;
  final Widget plants;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 800;
      final short = MediaQuery.sizeOf(context).height < 700;
      final text = landText(Strings.of(context), land.habitat);
      final white = Theme.of(
        context,
      ).textTheme.bodyMedium!.copyWith(color: Palette.white, height: 1.5);
      final size = wide
          ? (box.maxWidth * 0.08).clamp(72.0, 116.0)
          : short
          ? 42.0
          : (box.maxWidth * 0.17).clamp(54.0, 96.0);
      final words = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text.name,
                textScaler: TextScaler.noScaling,
                style: landTitle(size),
              ),
            ),
          ),
          Text(text.about, style: white.copyWith(fontSize: 16)),
          Link(
            uri: Uri.parse(land.source),
            target: LinkTarget.blank,
            builder: (context, follow) => InkWell(
              onTap: follow,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.xs),
                child: Text(
                  '${text.photo}\n\u2066${land.author}, ${land.license}\u2069',
                  style: white.copyWith(fontSize: 12),
                ),
              ),
            ),
          ),
        ],
      );
      if (wide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.xxl),
              child: SizedBox(width: box.maxWidth * 0.3, child: words),
            ),
            Expanded(child: plants),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.xs,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: words,
            ),
          ),
          plants,
        ],
      );
    },
  );
}

class _Plants extends StatelessWidget {
  const _Plants(
    this.snapshot,
    this.habitat, {
    required this.retry,
    required this.open,
    required this.openLand,
  });
  final AsyncSnapshot<List<Plant>> snapshot;
  final String habitat;
  final VoidCallback retry;
  final ValueChanged<Plant> open;
  final ValueChanged<String> openLand;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final loading = snapshot.connectionState != ConnectionState.done;
    final found = [
      for (final plant in snapshot.data ?? const <Plant>[])
        if (plant.habitats.contains(habitat)) plant,
    ];
    if (!loading && found.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Semantics(
          liveRegion: true,
          child: Panel(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(snapshot.hasError ? s.unavailable : s.empty),
                if (snapshot.hasError) ActionLink(s.retry, retry),
              ],
            ),
          ),
        ),
      );
    }
    final size = MediaQuery.sizeOf(context);
    final width = size.height < 700
        ? 92.0
        : size.width >= 1000
        ? 164.0
        : 118.0;
    final photoHeight = width == 164 ? 204.0 : width;
    return Semantics(
      label: loading ? s.loading : null,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(
          context,
        ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.md,
            children: [
              if (loading)
                for (var i = 0; i < 3; i++)
                  _Tile(
                    width: width,
                    height: photoHeight,
                    name: '',
                    picture: const ColoredBox(color: Colors.white24),
                  )
              else ...[
                for (final plant in found.take(8))
                  _Tile(
                    width: width,
                    height: photoHeight,
                    name: plant.commonName ?? plant.scientificName,
                    picture: PlantPhoto(url: plant.imageUrl, fill: true),
                    onTap: () => open(plant),
                  ),
                _Tile(
                  width: width,
                  height: photoHeight,
                  name: s.all,
                  picture: const ColoredBox(
                    color: Colors.white24,
                    child: Icon(Icons.arrow_forward, color: Palette.white),
                  ),
                  onTap: () => openLand(habitat),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.width,
    required this.height,
    required this.name,
    required this.picture,
    this.onTap,
  });
  final double width;
  final double height;
  final String name;
  final Widget picture;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        focusColor: Colors.white38,
        borderRadius: BorderRadius.circular(Space.radius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.xs,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(Space.radius),
              child: SizedBox(width: width, height: height, child: picture),
            ),
            Text(
              name,
              style: Theme.of(
                context,
              ).textTheme.titleMedium!.copyWith(color: Palette.white),
            ),
          ],
        ),
      ),
    ),
  );
}
