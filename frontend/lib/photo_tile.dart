import 'package:flutter/material.dart';
import 'theme.dart';

class PhotoShade extends CustomPainter {
  const PhotoShade({required this.above, required this.inside});
  final double above, inside;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Rect.fromLTRB(0, -above, size.width, size.height);
    final rise = (above + inside) / area.height;
    final shade = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: [0, rise / 2, rise, 1],
      colors: [
        for (final alpha in [0.0, 0.18, 0.58, 0.84])
          Palette.shade.withValues(alpha: alpha),
      ],
    );
    canvas.drawRect(area, Paint()..shader = shade.createShader(area));
  }

  @override
  bool shouldRepaint(PhotoShade oldDelegate) =>
      oldDelegate.above != above || oldDelegate.inside != inside;
}

class PhotoTile extends StatelessWidget {
  const PhotoTile({
    super.key,
    required this.photo,
    required this.height,
    required this.name,
    required this.onTap,
    this.latinName,
    this.selected,
  });
  final Widget photo;
  final double height;
  final String name;
  final String? latinName;
  final VoidCallback onTap;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final chosen = selected ?? false;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Palette.sage,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Space.radius),
          side: chosen
              ? const BorderSide(color: Palette.yellow, width: 4)
              : BorderSide.none,
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(child: photo),
            Container(
              constraints: BoxConstraints(minHeight: height),
              alignment: AlignmentDirectional.bottomStart,
              child: CustomPaint(
                painter: const PhotoShade(above: 12, inside: 40),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(14, 40, 14, 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: landTitle(17)),
                      if (latinName case final String latin)
                        Text(
                          latin,
                          textDirection: TextDirection.ltr,
                          style: Theme.of(context).textTheme.bodySmall!
                              .copyWith(
                                color: Palette.white,
                                fontFamily: 'Inter',
                                fontStyle: FontStyle.italic,
                              ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (chosen)
              const PositionedDirectional(
                top: Space.md,
                end: Space.md,
                child: Icon(Icons.check_circle, color: Palette.yellow),
              ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap, focusColor: Colors.white38),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
