import 'package:flutter/material.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

class ComingSoon extends StatelessWidget {
  const ComingSoon({
    super.key,
    required this.icon,
    required this.title,
    required this.note,
    required this.explore,
  });
  final IconData icon;
  final String title, note;
  final VoidCallback explore;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    return Panel(
      color: Palette.sage,
      padding: Space.xl,
      child: Column(
        children: [
          Icon(icon, size: 40, color: Palette.green),
          const SizedBox(height: Space.md),
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: t.headlineSmall,
            ),
          ),
          Text(s.pending, style: t.titleMedium),
          const SizedBox(height: Space.sm),
          Text(note, textAlign: TextAlign.center, style: t.bodyLarge),
          const SizedBox(height: Space.xl),
          FilledButton(onPressed: explore, child: Text(s.catalog)),
        ],
      ),
    );
  }
}
