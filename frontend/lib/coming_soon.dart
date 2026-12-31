import 'package:flutter/material.dart';
import 'l10n/generated/strings.dart';
import 'land_page.dart';
import 'lands.dart';
import 'theme.dart';

class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key, required this.bar, required this.explore});
  final Widget bar;
  final VoidCallback explore;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return LandPage(
      land: landOf('mountains'),
      bar: bar,
      share: 1,
      grand: true,
      title: s.learn,
      note: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.pending, style: landTitle(19).copyWith(color: Palette.yellow)),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(s.learnNote),
          ),
        ],
      ),
      action: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
        onPressed: explore,
        child: Text(s.catalog),
      ),
    );
  }
}
