import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'api_config.dart';
import 'catalog.dart';
import 'components.dart';
import 'details.dart';
import 'discovery.dart';
import 'home.dart';
import 'identify.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

void main() {
  // A raw release build may bypass the pre-build tool. Fail before any request.
  if (kReleaseMode) requireProductionApiBase(apiBaseUrl);
  runApp(const Lamina());
}

class Lamina extends StatefulWidget {
  const Lamina({super.key, this.load, this.catalog, this.identifier});
  final Catalog? catalog;
  final Future<List<Plant>> Function(String)? load;
  final Identifier? identifier;
  @override
  State<Lamina> createState() => _LaminaState();
}

class _LaminaState extends State<Lamina> {
  final client = http.Client();
  late final catalog = widget.catalog ?? Catalog(client);
  bool arabic = true;
  PageTab tab = PageTab.home;
  Future<List<Plant>>? preview;

  void refresh() {
    preview = null;
  }

  @override
  void dispose() {
    client.close();
    super.dispose();
  }

  void select(PageTab value) => setState(() => tab = value);

  void toggle() => setState(() {
    arabic = !arabic;
    preview = null;
  });

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Lamina',
    debugShowCheckedModeBanner: false,
    theme: laminaTheme(arabic),
    locale: Locale(arabic ? 'ar' : 'en'),
    supportedLocales: Strings.supportedLocales,
    localizationsDelegates: Strings.localizationsDelegates,
    home: Builder(
      builder: (context) {
        final s = Strings.of(context);
        void open(Plant plant) {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  PlantPage(catalog: catalog, id: plant.id, toggle: toggle),
            ),
          );
        }

        void identify() {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => IdentifyPage(
                toggle: toggle,
                open: open,
                identifier:
                    widget.identifier ??
                    (photo, language) =>
                        requestCandidates(client, photo, language),
              ),
            ),
          );
        }

        final titles = [s.home, s.explore, s.traits, s.learn, s.saudi];
        const icons = [
          Icons.home_outlined,
          Icons.search,
          Icons.tune,
          Icons.menu_book_outlined,
          Icons.location_on_outlined,
        ];
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: tab == PageTab.explore || tab == PageTab.traits
                      ? Space.catalogWidth
                      : Space.maxWidth,
                ),
                child: SingleChildScrollView(
                  key: ValueKey(tab),
                  padding: MediaQuery.sizeOf(context).width >= 680
                      ? const EdgeInsets.fromLTRB(24, 16, 24, 32)
                      : const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(
                            radius: 18,
                            backgroundColor: Palette.yellow,
                            child: Icon(
                              Icons.spa_outlined,
                              color: Palette.green,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          const Expanded(
                            child: Text(
                              'Lamina',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w600,
                                fontSize: 21,
                                color: Palette.green,
                              ),
                            ),
                          ),
                          IconButton.filledTonal(
                            tooltip: arabic ? 'English' : 'العربية',
                            style: IconButton.styleFrom(
                              backgroundColor: Palette.white,
                              foregroundColor: Palette.green,
                              minimumSize: const Size.square(48),
                            ),
                            onPressed: toggle,
                            icon: const Icon(Icons.translate, size: 20),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.lg),
                      if (tab == PageTab.home)
                        Home(
                          preview: preview ??= (widget.load ?? catalog.preview)(
                            arabic ? 'ar' : 'en',
                          ),
                          retry: () => setState(refresh),
                          select: select,
                          open: open,
                          identify: identify,
                        )
                      else if (tab == PageTab.explore)
                        Explore(catalog: catalog, open: open)
                      else if (tab == PageTab.traits)
                        TraitSearch(catalog: catalog, open: open)
                      else ...[
                        const SizedBox(height: Space.xxl),
                        Panel(
                          color: Palette.sage,
                          child: Column(
                            children: [
                              Icon(
                                icons[tab.index],
                                size: 40,
                                color: Palette.green,
                              ),
                              const SizedBox(height: Space.md),
                              Text(
                                titles[tab.index],
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (tab == PageTab.saudi) ...[
                                Text(s.saudiNote, textAlign: TextAlign.center),
                                ActionLink(
                                  s.catalog,
                                  () => select(PageTab.explore),
                                ),
                              ] else
                                Text(s.pending),
                              const SizedBox(height: Space.lg),
                              FilledButton(
                                onPressed: () => select(PageTab.home),
                                child: Text(s.back),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: Space.maxWidth),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Palette.sage)),
                  ),
                  child: NavigationBar(
                    backgroundColor: Palette.ivory,
                    elevation: 0,
                    height: 74,
                    indicatorColor: Palette.butter,
                    selectedIndex: tab == PageTab.saudi ? 1 : tab.index,
                    onDestinationSelected: (i) => select(PageTab.values[i]),
                    labelTextStyle: WidgetStateProperty.resolveWith(
                      (states) =>
                          Theme.of(context).textTheme.bodySmall!.copyWith(
                            color: Palette.green,
                            fontWeight: states.contains(WidgetState.selected)
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                    ),
                    destinations: [
                      for (int i = 0; i < 4; i++)
                        NavigationDestination(
                          icon: Icon(icons[i], color: Palette.green),
                          label: titles[i],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
