import 'package:flutter/material.dart';
import 'package:url_launcher/link.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

typedef Land = ({
  String habitat,
  Alignment focus,
  Color color,
  bool sharp,
  List<Offset> ridge,
  String author,
  String license,
  String source,
});

const lands = <Land>[
  (
    habitat: 'sands',
    focus: Alignment(0.76, 0),
    color: Color(0xff6B4A2F),
    sharp: false,
    ridge: [
      Offset(0, 52),
      Offset(60, 42),
      Offset(130, 14),
      Offset(200, 24),
      Offset(270, 54),
      Offset(340, 44),
      Offset(410, 40),
      Offset(500, 56),
    ],
    author: 'Saudi Press Agency',
    license: 'CC BY-SA 4.0',
    source:
        "https://commons.wikimedia.org/wiki/File:Uruq_Bani_Ma'arid_Reserve,_Saudi_Arabia_(2025).jpg",
  ),
  (
    habitat: 'plains',
    focus: Alignment(-0.32, 0),
    color: Color(0xff5E6B3A),
    sharp: false,
    ridge: [
      Offset(0, 58),
      Offset(90, 52),
      Offset(180, 48),
      Offset(270, 42),
      Offset(380, 50),
      Offset(500, 50),
    ],
    author: 'Alswedi07',
    license: 'CC BY-SA 4.0',
    source:
        'https://commons.wikimedia.org/wiki/File:%D8%B1%D8%A8%D9%8A%D8%B9_%D8%A7%D9%84%D8%AD%D8%B6%D9%86_%D8%A8%D8%A7%D9%84%D8%B1%D9%85%D9%8A%D8%B6%D8%A9.jpg',
  ),
  (
    habitat: 'valleys',
    focus: Alignment(0.72, 0),
    color: Color(0xff6A4634),
    sharp: true,
    ridge: [
      Offset(0, 14),
      Offset(38, 12),
      Offset(56, 24),
      Offset(84, 22),
      Offset(104, 48),
      Offset(170, 62),
      Offset(240, 68),
      Offset(300, 64),
      Offset(340, 40),
      Offset(372, 38),
      Offset(392, 18),
      Offset(436, 16),
      Offset(460, 6),
      Offset(500, 8),
    ],
    author: 'Clemens Schmillen',
    license: 'CC BY-SA 4.0',
    source: 'https://commons.wikimedia.org/wiki/File:Wadi_al-Disah1.jpg',
  ),
  (
    habitat: 'mountains',
    focus: Alignment(-0.4, 0),
    color: Color(0xff3F5348),
    sharp: true,
    ridge: [
      Offset(0, 60),
      Offset(40, 44),
      Offset(66, 50),
      Offset(112, 20),
      Offset(134, 28),
      Offset(170, 2),
      Offset(206, 30),
      Offset(232, 24),
      Offset(276, 52),
      Offset(318, 34),
      Offset(352, 44),
      Offset(398, 12),
      Offset(430, 30),
      Offset(462, 22),
      Offset(500, 46),
    ],
    author: 'Richard Mortel',
    license: 'CC BY 2.0',
    source:
        'https://commons.wikimedia.org/wiki/File:Sarawat_Mountains,_Asir_Region,_Saudi_Arabia_(6).jpg',
  ),
  (
    habitat: 'coasts',
    focus: Alignment.center,
    color: Color(0xff2F5B5C),
    sharp: false,
    ridge: [
      Offset(0, 60),
      Offset(60, 54),
      Offset(130, 60),
      Offset(200, 56),
      Offset(260, 58),
      Offset(330, 62),
      Offset(410, 55),
      Offset(500, 60),
    ],
    author: 'Saudi Press Agency',
    license: 'CC BY-SA 4.0',
    source:
        'https://commons.wikimedia.org/wiki/File:Al-Qandal_Forest,_Farasan_Governorate_in_Saudi_Arabia,_2024.jpg',
  ),
];

Land landOf(String? habitat) => lands.firstWhere(
  (land) => land.habitat == habitat,
  orElse: () => lands.first,
);

({String name, String about, String photo}) landText(
  Strings s,
  String habitat,
) => switch (habitat) {
  'sands' => (name: s.sands, about: s.sandsAbout, photo: s.sandsPhoto),
  'plains' => (name: s.plainsShort, about: s.plainsAbout, photo: s.plainsPhoto),
  'valleys' => (name: s.valleys, about: s.valleysAbout, photo: s.valleysPhoto),
  'mountains' => (
    name: s.mountains,
    about: s.mountainsAbout,
    photo: s.mountainsPhoto,
  ),
  _ => (name: s.coastsShort, about: s.coastsAbout, photo: s.coastsPhoto),
};

class LandCredit extends StatelessWidget {
  const LandCredit(this.land, {super.key});
  final Land land;

  @override
  Widget build(BuildContext context) => Link(
    uri: Uri.parse(land.source),
    target: LinkTarget.blank,
    builder: (context, follow) => InkWell(
      onTap: follow,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: Text(
          '${landText(Strings.of(context), land.habitat).photo}\n\u2066${land.author}, ${land.license}\u2069',
          style: Theme.of(
            context,
          ).textTheme.bodySmall!.copyWith(color: Palette.white, height: 1.5),
        ),
      ),
    ),
  );
}

class RidgeClipper extends CustomClipper<Path> {
  const RidgeClipper(this.land);
  final Land land;
  static const height = 80.0;

  @override
  Path getClip(Size size) {
    final points = [
      for (final point in land.ridge)
        Offset(point.dx / 500 * size.width, point.dy),
    ];
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final from = points[i - 1];
      final to = points[i];
      final middle = (from.dx + to.dx) / 2;
      if (land.sharp) {
        path.lineTo(to.dx, to.dy);
      } else {
        path.cubicTo(middle, from.dy, middle, to.dy, to.dx, to.dy);
      }
    }
    return path
      ..lineTo(size.width, size.height)
      ..close();
  }

  @override
  bool shouldReclip(RidgeClipper oldClipper) => oldClipper.land != land;
}
