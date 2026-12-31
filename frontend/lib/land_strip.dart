import 'package:flutter/material.dart';
import 'theme.dart';

class LandStrip extends StatelessWidget {
  const LandStrip({
    super.key,
    required this.names,
    required this.scroll,
    required this.position,
    required this.select,
  });
  final List<String> names;
  final Listenable scroll;
  final double Function() position;
  final ValueChanged<int> select;
  static const _profileHeight = 46.0;

  static double height(BuildContext context) =>
      _profileHeight + _labelHeight(context);

  static double _labelHeight(BuildContext context) =>
      44 * _scaler(context).scale(16) / 16;

  static TextScaler _scaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _profileHeight,
          child: CustomPaint(painter: _ProfilePainter(scroll, position)),
        ),
        Material(
          color: Palette.ivory,
          child: SizedBox(
            height: _labelHeight(context),
            child: AnimatedBuilder(
              animation: scroll,
              builder: (context, _) {
                final current = position().round();
                return Row(
                  textDirection: TextDirection.rtl,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, name) in names.indexed)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: i == current,
                          child: InkWell(
                            onTap: () => select(i),
                            child: Center(
                              child: Text(
                                name,
                                maxLines: 1,
                                textScaler: _scaler(context),
                                style: style.copyWith(
                                  color: i == current
                                      ? Palette.ink
                                      : Palette.muted,
                                  fontWeight: i == current
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfilePainter extends CustomPainter {
  _ProfilePainter(Listenable scroll, this.position) : super(repaint: scroll);
  final double Function() position;

  static const _ground = [
    Offset(0, 42),
    Offset(60, 41),
    Offset(88, 34),
    Offset(122, 3),
    Offset(134, 9),
    Offset(148, 3),
    Offset(162, 14),
    Offset(182, 10),
    Offset(210, 20),
    Offset(238, 27),
    Offset(260, 23),
    Offset(300, 27),
    Offset(350, 29),
    Offset(400, 31),
    Offset(438, 34),
    Offset(470, 30),
    Offset(500, 33),
  ];

  double _groundAt(double x) {
    final next = _ground.indexWhere((point) => point.dx >= x);
    if (next <= 0) return _ground.first.dy;
    final from = _ground[next - 1];
    final to = _ground[next];
    return from.dy + (to.dy - from.dy) * (x - from.dx) / (to.dx - from.dx);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width / 500;
    final ground = Path()..moveTo(0, size.height + 1);
    for (final point in _ground) {
      ground.lineTo(point.dx * wide, point.dy);
    }
    ground.lineTo(size.width, size.height + 1);
    canvas.drawPath(ground, Paint()..color = Palette.ivory);

    final x = 450 - position() * 100;
    canvas.translate(x * wide, _groundAt(x));
    final line = Paint()
      ..color = Palette.green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final leaf = Path()
      ..moveTo(0, -12)
      ..cubicTo(-12, -13, -14, -25, 0, -35)
      ..cubicTo(14, -25, 12, -13, 0, -12);
    canvas.drawLine(Offset.zero, const Offset(0, -16), line);
    canvas.drawPath(leaf, Paint()..color = Palette.yellow);
    canvas.drawPath(leaf, line..strokeWidth = 2.5);
  }

  @override
  bool shouldRepaint(_ProfilePainter oldDelegate) => true;
}
