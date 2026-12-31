import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'catalog.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

int _next(int month) => month % 12 + 1;
int _previous(int month) => month == 1 ? 12 : month - 1;

String _monthNames(Strings s, List<int> months) {
  if (months.length == 12) return s.allYear;
  String name(int month) =>
      DateFormat.MMMM(s.localeName).format(DateTime(2026, month));
  final ranges = <String>[];
  for (final first in months) {
    if (months.contains(_previous(first))) continue;
    var last = first;
    while (months.contains(_next(last))) {
      last = _next(last);
    }
    ranges.add(
      first == last ? name(first) : s.monthRange(name(first), name(last)),
    );
  }
  return ranges.join(s.localeName == 'ar' ? '، ' : ', ');
}

class Seasons extends StatelessWidget {
  const Seasons(this.seasons, {super.key});
  final List<Season> seasons;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final season in seasons) ...[
          Text(
            season.kind == 'planting'
                ? s.plantingIn(season.place)
                : s.floweringIn(season.place),
            style: t.bodyMedium,
          ),
          Text(
            _monthNames(s, season.months),
            style: t.titleMedium!.copyWith(color: Palette.green),
          ),
          const SizedBox(height: Space.sm),
          _Months(season),
          const SizedBox(height: Space.xl),
        ],
        Text(s.seasonNote, style: t.bodyMedium),
      ],
    );
  }
}

class _Months extends StatelessWidget {
  const _Months(this.season);
  final Season season;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      spacing: 3,
      children: [
        for (var month = 1; month <= 12; month++) Expanded(child: _cell(month)),
      ],
    ),
  );

  Widget _cell(int month) {
    var background = Palette.ivory;
    var number = Palette.muted;
    if (season.months.contains(month)) {
      final planting = season.kind == 'planting';
      background = planting ? Palette.green : Palette.yellow;
      number = planting ? Palette.white : Palette.ink;
    }
    return Container(
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: FittedBox(
        child: Text(
          '$month',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: number,
          ),
        ),
      ),
    );
  }
}
