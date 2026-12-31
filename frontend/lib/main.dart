import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'account_form.dart';
import 'account_gate.dart';
import 'accounts.dart';
import 'api_config.dart';
import 'catalog.dart';
import 'coming_soon.dart';
import 'components.dart';
import 'details.dart';
import 'discovery.dart';
import 'firebase_config.dart';
import 'habitat_page.dart';
import 'home.dart';
import 'identify.dart';
import 'l10n/generated/strings.dart';
import 'navigation.dart';
import 'theme.dart';

void main() {
  // A raw release build may bypass the pre-build tool. Fail before any request.
  if (kReleaseMode) {
    requireProductionApiBase(apiBaseUrl);
    requireFirebaseSettings(firebaseSettings);
  }
  final hasAccounts = firebaseSettings.projectId.isNotEmpty;
  runApp(
    Lamina(accounts: hasAccounts ? FirebaseAccounts(firebaseSettings) : null),
  );
}

class Lamina extends StatefulWidget {
  const Lamina({
    super.key,
    this.load,
    this.catalog,
    this.identifier,
    this.accounts,
  });
  final Catalog? catalog;
  final Future<List<Plant>> Function(String)? load;
  final Identifier? identifier;
  final Accounts? accounts;
  @override
  State<Lamina> createState() => _LaminaState();
}

class _LaminaState extends State<Lamina> {
  late final http.Client client = switch (widget.accounts) {
    final Accounts accounts => SignedClient(http.Client(), accounts),
    null => http.Client(),
  };
  late Stream<Account?>? accountChanges = watchAccount();
  late final catalog = widget.catalog ?? Catalog(client);
  bool arabic = true;
  PageTab tab = PageTab.home;
  bool searching = false;
  Future<List<Plant>>? plants;

  void refresh() {
    plants = null;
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
    plants = null;
  });

  Stream<Account?>? watchAccount() => widget.accounts?.changes().map((account) {
    if (account == null) {
      tab = PageTab.home;
      plants = null;
    }
    return account;
  });

  void reconnect() => setState(() => accountChanges = watchAccount());

  @override
  Widget build(BuildContext context) {
    final accounts = widget.accounts;
    if (accounts == null) return app(home());
    return StreamBuilder<Account?>(
      stream: accountChanges,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return app(_Startup(retry: reconnect));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return app(const _Startup());
        }
        final account = snapshot.data;
        if (account != null && account.verified) {
          return app(home(account), signedIn: true);
        }
        return app(
          AccountGate(accounts: accounts, account: account, toggle: toggle),
        );
      },
    );
  }

  Widget app(Widget page, {bool signedIn = false}) => MaterialApp(
    key: ValueKey(signedIn),
    title: 'Lamina',
    color: Palette.ivory,
    debugShowCheckedModeBanner: false,
    theme: laminaTheme(arabic),
    locale: Locale(arabic ? 'ar' : 'en'),
    supportedLocales: Strings.supportedLocales,
    localizationsDelegates: Strings.localizationsDelegates,
    home: page,
  );

  Widget home([Account? account]) => Builder(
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

      void openHabitat(String habitat) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => HabitatPage(
              catalog: catalog,
              habitat: habitat,
              open: open,
              toggle: toggle,
            ),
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
      final header = Row(
        children: [
          Expanded(
            child: Wordmark(
              color: tab == PageTab.home ? Palette.white : Palette.green,
            ),
          ),
          if (account != null)
            _AccountMenu(account, signOut: widget.accounts!.signOut),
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
      );
      final page = tab == PageTab.home
          ? Home(
              header: header,
              plants: plants ??= (widget.load ?? catalog.plants)(
                arabic ? 'ar' : 'en',
              ),
              retry: () => setState(refresh),
              search: search,
              identify: identify,
              open: open,
              openLand: openHabitat,
            )
          : SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: tab == PageTab.learn
                        ? Space.maxWidth
                        : Space.catalogWidth,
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
                        header,
                        const SizedBox(height: Space.lg),
                        if (tab == PageTab.explore)
                          Explore(
                            catalog: catalog,
                            open: open,
                            autofocus: searching,
                          )
                        else if (tab == PageTab.traits)
                          TraitSearch(catalog: catalog, open: open)
                        else
                          ComingSoon(
                            icon: Icons.menu_book_outlined,
                            title: s.learn,
                            note: s.learnNote,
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
                    selected: tab.index,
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
                  selected: tab.index,
                  select: selectIndex,
                ),
        ),
      );
    },
  );
}

class _AccountMenu extends StatelessWidget {
  const _AccountMenu(this.account, {required this.signOut});
  final Account account;
  final VoidCallback signOut;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return PopupMenuButton<void>(
      tooltip: s.account,
      position: PopupMenuPosition.under,
      color: Palette.white,
      icon: const Icon(Icons.person_outline),
      style: IconButton.styleFrom(
        backgroundColor: Palette.white,
        foregroundColor: Palette.green,
      ),
      constraints: const BoxConstraints(minWidth: 200, maxWidth: 320),
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Text(
            account.email,
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        PopupMenuItem(onTap: signOut, child: Text(s.signOut)),
      ],
    );
  }
}

class _Startup extends StatelessWidget {
  const _Startup({this.retry});
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: retry == null
              ? CircularProgressIndicator(semanticsLabel: s.openingLamina)
              : CatalogStatus(
                  s.offline,
                  icon: Icons.cloud_off_outlined,
                  action: retry,
                ),
        ),
      ),
    );
  }
}
