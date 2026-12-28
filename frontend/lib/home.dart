import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

enum PageTab { home, explore, traits, learn, saudi }

class Home extends StatelessWidget {
  const Home({
    super.key,
    required this.preview,
    required this.retry,
    required this.select,
    required this.open,
    required this.identify,
  });
  final Future<List<Plant>> preview;
  final VoidCallback retry;
  final ValueChanged<PageTab> select;
  final ValueChanged<Plant> open;
  final VoidCallback identify;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    final lastSpace = s.welcome.lastIndexOf(' ');
    void explore() => select(PageTab.explore);
    void learn() => select(PageTab.learn);
    Widget shortcut(
      PageTab tab,
      IconData icon,
      String title,
      String hint,
      Color color,
    ) {
      final accent = tab == PageTab.traits ? Palette.green : Palette.ochre;
      return Panel(
        color: color,
        onTap: () => select(tab),
        padding: Space.md,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accent),
            const SizedBox(height: Space.sm),
            Text(title, style: t.titleMedium),
            const SizedBox(height: Space.xs),
            Text(
              hint,
              style: t.bodyMedium!.copyWith(
                color: tab == PageTab.traits ? Palette.muted : Palette.ochre,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          label: s.welcome,
          excludeSemantics: true,
          child: Wrap(
            spacing: Space.xs,
            children: [
              if (lastSpace > 0)
                Text(s.welcome.substring(0, lastSpace), style: t.headlineSmall),
              // Wrap the flower together with the last word on small screens.
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Space.xs,
                children: [
                  Flexible(
                    child: Text(
                      s.welcome.substring(lastSpace + 1),
                      style: t.headlineSmall,
                    ),
                  ),
                  const CustomPaint(
                    key: ValueKey('welcomeSunflower'),
                    size: Size.square(22),
                    painter: _SunflowerPainter(),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(s.intro, style: t.bodyLarge),
        const SizedBox(height: Space.lg),
        PlantSearch(open: explore),
        const SizedBox(height: Space.md),
        Panel(
          onTap: identify,
          padding: Space.md,
          child: Row(
            spacing: Space.md,
            children: [
              const CircleAvatar(
                radius: 24,
                backgroundColor: Palette.green,
                child: Icon(Icons.photo_camera_outlined, color: Palette.white),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.identify, style: t.titleMedium),
                    Text(s.identifyHint, style: t.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        CardRows(
          [
            shortcut(
              PageTab.traits,
              Icons.tune,
              s.byTrait,
              s.traitHint,
              Palette.sage,
            ),
            shortcut(
              PageTab.saudi,
              Icons.location_on_outlined,
              s.saudi,
              s.localHint,
              Palette.butter,
            ),
          ],
          columns:
              MediaQuery.textScalerOf(context).scale(16) > 22 &&
                  MediaQuery.sizeOf(context).width < 480
              ? 1
              : 2,
          gap: Space.sm,
        ),
        const SizedBox(height: Space.md),
        SectionHeader(s.catalog, ActionLink(s.all, explore)),
        const SizedBox(height: Space.xs),
        FutureBuilder<List<Plant>>(
          future: preview,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return CatalogStatus(s.loading, loading: true);
            }
            final plants = snapshot.data;
            if (plants == null || plants.isEmpty) {
              return CatalogStatus(
                snapshot.hasError ? s.unavailable : s.empty,
                icon: snapshot.hasError
                    ? Icons.cloud_off_outlined
                    : Icons.eco_outlined,
                action: retry,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlantGrid(plants, open: open, preview: true),
                const SizedBox(height: Space.sm),
                const DemoNotice(),
              ],
            );
          },
        ),
        const SizedBox(height: Space.lg),
        Panel(
          color: Palette.butter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.md,
                runSpacing: Space.sm,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.wb_sunny_outlined,
                        color: Palette.ochre,
                        size: 22,
                      ),
                      const SizedBox(width: Space.sm),
                      Flexible(child: Text(s.daily, style: t.titleLarge)),
                    ],
                  ),
                  Text(
                    s.withLamina,
                    style: t.bodySmall!.copyWith(color: Palette.ochre),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              Text(s.pending, style: t.titleMedium),
              const SizedBox(height: Space.xs),
              Text(
                s.factHint,
                style: t.bodyMedium!.copyWith(color: Palette.ochre),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ActionLink(s.more, learn, arrow: true),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SunflowerPainter extends CustomPainter {
  const _SunflowerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()..color = Palette.green;
    canvas.drawRect(const Rect.fromLTRB(11, 14, 13, 23), paint);
    final leaves = Path()
      ..moveTo(12, 23)
      ..quadraticBezierTo(5, 23, 4, 17)
      ..quadraticBezierTo(10, 17, 12, 22)
      ..quadraticBezierTo(14, 17, 20, 17)
      ..quadraticBezierTo(19, 23, 12, 23);
    canvas.drawPath(leaves, paint);

    canvas.translate(12, 9);
    paint.color = Palette.yellow;
    for (var i = 0; i < 12; i++) {
      canvas.drawOval(const Rect.fromLTRB(-1.8, -8.5, 1.8, -3), paint);
      canvas.rotate(math.pi / 6);
    }
    canvas.drawCircle(Offset.zero, 4.6, paint..color = Palette.ochre);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SunflowerPainter oldDelegate) => false;
}
