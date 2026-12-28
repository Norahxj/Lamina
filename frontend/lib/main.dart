import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'api_config.dart';
import 'catalog.dart';
import 'coming_soon.dart';
import 'details.dart';
import 'discovery.dart';
import 'home.dart';
import 'identify.dart';
import 'l10n/generated/strings.dart';
import 'navigation.dart';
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
  bool searching = false;
  Future<List<Plant>>? preview;

  void refresh() {
    preview = null;
  }

  @override
  void dispose() {
    client.close();
    super.dispose();
  }

  void select(PageTab value) => setState(() {
    tab = value;
    searching = false;
  });

  void search() => setState(() {
    tab = PageTab.explore;
    searching = true;
  });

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

        final destinations = [
          (icon: Icons.home_outlined, label: s.home),
          (icon: Icons.search, label: s.explore),
          (icon: Icons.tune, label: s.traits),
          (icon: Icons.menu_book_outlined, label: s.learn),
        ];
        void selectIndex(int index) => select(PageTab.values[index]);
        final wide = MediaQuery.sizeOf(context).width >= 1000;
        final selectedIndex = tab == PageTab.saudi ? 1 : tab.index;
        final page = SafeArea(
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
                        search: search,
                        open: open,
                        identify: identify,
                      )
                    else if (tab == PageTab.explore)
                      Explore(
                        catalog: catalog,
                        open: open,
                        autofocus: searching,
                      )
                    else if (tab == PageTab.traits)
                      TraitSearch(catalog: catalog, open: open)
                    else if (tab == PageTab.learn)
                      ComingSoon(
                        icon: Icons.menu_book_outlined,
                        title: s.learn,
                        note: s.learnNote,
                        explore: () => select(PageTab.explore),
                      )
                    else
                      ComingSoon(
                        icon: Icons.location_on_outlined,
                        title: s.saudi,
                        note: s.saudiNote,
                        explore: () => select(PageTab.explore),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        return PopScope(
          canPop: tab == PageTab.home,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) select(PageTab.home);
          },
          child: Scaffold(
            body: Row(
              children: [
                if (wide) ...[
                  FocusTraversalGroup(
                    child: SideNavigation(
                      destinations: destinations,
                      selected: selectedIndex,
                      select: selectIndex,
                    ),
                  ),
                  const VerticalDivider(width: 1, color: Palette.sage),
                ],
                Expanded(
                  key: const ValueKey('page'),
                  child: FocusTraversalGroup(child: page),
                ),
              ],
            ),
            bottomNavigationBar: wide
                ? null
                : BottomNavigation(
                    destinations: destinations,
                    selected: selectedIndex,
                    select: selectIndex,
                  ),
          ),
        );
      },
    ),
  );
}
