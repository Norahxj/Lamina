import 'package:flutter/material.dart';
import 'components.dart';
import 'lands.dart';
import 'photo_tile.dart';
import 'theme.dart';

class LandPage extends StatefulWidget {
  const LandPage({
    super.key,
    required this.land,
    this.photo,
    this.bar,
    this.toggle,
    this.title,
    this.note,
    this.action,
    this.body,
    this.share = 0.42,
    this.grand = false,
    this.maxWidth = Space.catalogWidth,
  });
  final Land land;
  final Widget? photo, bar, note, action, body;
  final VoidCallback? toggle;
  final String? title;
  final double share, maxWidth;
  final bool grand;

  @override
  State<LandPage> createState() => _LandPageState();
}

class _LandPageState extends State<LandPage> {
  final scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final viewHeight = box.maxHeight * widget.share;
      return Stack(
        children: [
          SingleChildScrollView(
            controller: scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: viewHeight),
                  child: _LandView(widget, scroll),
                ),
                if (widget.body case final Widget body)
                  ColoredBox(
                    color: Palette.ivory,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: Space.sm,
                        bottom: Space.xxl,
                      ),
                      child: _PageWidth(widget.maxWidth, child: body),
                    ),
                  ),
              ],
            ),
          ),
          if (widget.toggle case final VoidCallback toggle)
            AnimatedBuilder(
              animation: scroll,
              builder: (context, _) => _BackBar(
                toggle,
                title: scroll.offset > viewHeight - RidgeClipper.height * 1.5
                    ? widget.title ?? ''
                    : null,
              ),
            ),
        ],
      );
    },
  );
}

class _BackBar extends StatelessWidget {
  const _BackBar(this.toggle, {required this.title});
  final VoidCallback toggle;
  final String? title;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: title == null ? Colors.transparent : Palette.ivory,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.sm,
        ),
        child: Row(
          spacing: Space.md,
          children: [
            BackButton(style: roundButton),
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  title ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            LanguageButton(toggle),
          ],
        ),
      ),
    ),
  );
}

class _PageWidth extends StatelessWidget {
  const _PageWidth(this.maxWidth, {required this.child});
  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: Container(
      width: double.infinity,
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width >= 680
            ? Space.xl
            : Space.lg,
      ),
      child: child,
    ),
  );
}

class _LandView extends StatelessWidget {
  const _LandView(this.page, this.scroll);
  final LandPage page;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: _SlowScroll(
          scroll,
          child: ColoredBox(
            color: page.land.color,
            child: page.photo ?? LandPhoto(page.land),
          ),
        ),
      ),
      Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Palette.shade.withValues(alpha: 0.67),
                  Palette.shade.withValues(alpha: 0),
                ],
              ),
            ),
            child: const SafeArea(bottom: false, child: SizedBox(height: 64)),
          ),
          CustomPaint(
            painter: const PhotoShade(above: 72, inside: 60),
            child: Padding(
              padding: const EdgeInsets.only(
                top: 60,
                bottom: RidgeClipper.height,
              ),
              child: _PageWidth(page.maxWidth, child: _Words(page)),
            ),
          ),
        ],
      ),
      if (page.bar case final Widget bar)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.sm),
              child: _PageWidth(page.maxWidth, child: bar),
            ),
          ),
        ),
      Positioned(
        left: 0,
        right: 0,
        bottom: -1,
        height: RidgeClipper.height,
        child: ClipPath(
          clipper: RidgeClipper(page.land),
          child: const ColoredBox(color: Palette.ivory),
        ),
      ),
    ],
  );
}

class _SlowScroll extends StatelessWidget {
  const _SlowScroll(this.scroll, {required this.child});
  final ScrollController scroll;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedBuilder(
      animation: scroll,
      child: child,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, scroll.hasClients ? scroll.offset * 0.35 : 0),
        child: child,
      ),
    );
  }
}

class _Words extends StatelessWidget {
  const _Words(this.page);
  final LandPage page;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final title = page.title;
      final note = page.note;
      final size = page.grand
          ? (box.maxWidth * 0.18).clamp(54.0, 116.0)
          : (box.maxWidth * 0.105).clamp(28.0, 52.0);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Semantics(
              header: true,
              child: page.grand
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        textScaler: TextScaler.noScaling,
                        style: landTitle(size),
                      ),
                    )
                  : Text(
                      title,
                      textScaler: MediaQuery.textScalerOf(
                        context,
                      ).clamp(maxScaleFactor: 1.3),
                      style: landTitle(size),
                    ),
            ),
          if (note != null)
            Padding(
              padding: EdgeInsets.only(top: size * 0.2),
              child: DefaultTextStyle(
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge!.copyWith(color: Palette.white),
                child: note,
              ),
            ),
          if (page.action case final Widget action)
            Padding(
              padding: const EdgeInsets.only(top: Space.md, bottom: Space.sm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: action,
              ),
            ),
          if (page.photo == null) LandCredit(page.land),
        ],
      );
    },
  );
}

class LandPhoto extends StatelessWidget {
  const LandPhoto(this.land, {super.key});
  final Land land;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/lands/${land.habitat}.webp',
    fit: BoxFit.cover,
    alignment: land.focus,
    excludeFromSemantics: true,
  );
}

class LandTiles extends StatelessWidget {
  const LandTiles({
    super.key,
    required this.names,
    required this.select,
    this.selected,
  });
  final Map<String, String> names;
  final ValueChanged<String> select;
  final String? selected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.md,
        children: [
          for (final MapEntry(key: habitat, value: name) in names.entries)
            SizedBox(
              width: 136,
              child: PhotoTile(
                photo: LandPhoto(landOf(habitat)),
                name: name,
                height: 168,
                selected: habitat == selected,
                onTap: () => select(habitat),
              ),
            ),
        ],
      ),
    ),
  );
}
