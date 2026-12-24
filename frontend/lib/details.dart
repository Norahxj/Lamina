import 'package:flutter/material.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

class PlantPage extends StatelessWidget {
  const PlantPage({
    super.key,
    required this.catalog,
    required this.id,
    required this.toggle,
  });
  final Catalog catalog;
  final String id;
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    final lang = s.localeName;
    Widget section(IconData icon, String title, String? text) => Panel(
      padding: 0,
      child: ExpansionTile(
        shape: const Border(),
        leading: Icon(icon, color: Palette.green),
        title: Text(title, style: t.titleMedium),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Text(text ?? s.missing, style: t.bodyLarge)],
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(s.details),
        backgroundColor: Palette.ivory,
        actions: [
          IconButton(
            tooltip: lang == 'ar' ? 'English' : 'العربية',
            icon: const Icon(Icons.translate),
            onPressed: toggle,
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Space.maxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                RequestView<PlantDetails>(
                  key: ValueKey(lang),
                  load: () => catalog.details(lang, id),
                  content: (d) {
                    final photo = d.images.firstOrNull;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: Space.md,
                      children: [
                        PlantPhoto(large: true, url: photo?.url),
                        if (photo?.credit case final String credit)
                          Text(credit, style: t.bodySmall),
                        Text(s.demo, style: t.bodySmall),
                        if (d.plant.commonName case final String name)
                          Text(name, style: t.headlineSmall),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            d.plant.scientificName,
                            textDirection: TextDirection.ltr,
                            style: t.titleLarge!.copyWith(
                              fontFamily: 'Inter',
                              fontStyle: FontStyle.italic,
                              color: Palette.green,
                            ),
                          ),
                        ),
                        if (d.family != null) Text('${s.family}: ${d.family}'),
                        Text(
                          d.description ?? s.noDescription,
                          style: t.bodyLarge,
                        ),
                        const SizedBox(height: Space.sm),
                        RequestView<List<Trait>>(
                          load: () => catalog.traits(lang, id),
                          content: (traits) => section(
                            Icons.tune,
                            s.traits,
                            traits.isEmpty
                                ? null
                                : traits
                                      .map((e) => '${e.label}: ${e.value}')
                                      .join('\n'),
                          ),
                        ),
                        section(
                          Icons.location_on_outlined,
                          s.distribution,
                          d.regions.isEmpty
                              ? null
                              : '${s.regionNote}\n\n${d.regions.join('\n')}',
                        ),
                        if (d.habitat != null)
                          section(
                            Icons.landscape_outlined,
                            s.habitat,
                            d.habitat,
                          ),
                        if (d.care != null)
                          section(Icons.water_drop_outlined, s.care, d.care),
                        if (d.toxicity != null)
                          section(Icons.info_outline, s.toxicity, d.toxicity),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
