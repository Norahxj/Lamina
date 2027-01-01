import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamina/catalog.dart';
import 'package:lamina/components.dart';
import 'package:lamina/details.dart';
import 'package:lamina/discovery.dart';
import 'package:lamina/identify.dart';
import 'package:lamina/land_page.dart';
import 'package:lamina/main.dart';
import 'package:url_launcher/link.dart';

class Fixture {
  final requests = <Uri>[];
  bool offline = false;
  bool missing = false;
  bool empty = false;
  bool noSections = false;
  bool approved = false;
  bool sourced = false;
  int count = 1;
  String? photo;
  late final catalog = Catalog(
    MockClient((request) async {
      final uri = request.url;
      requests.add(uri);
      if (offline) return http.Response('', 503);
      final lang = uri.queryParameters['lang'];
      final ar = lang == 'ar';
      final item = {
        'id': 'abc',
        'scientific_name': 'Test A',
        'common_name': ar ? 'اختبار' : 'Test',
        'english_name': 'Test',
        'image_url': photo,
        'habitats': ['sands'],
        'review_status': approved
            ? 'approved'
            : sourced
            ? 'sourced'
            : 'demo',
      };
      final trait = {
        'trait_name': 'leaf_color',
        'trait_label': ar ? 'اللون' : 'Color',
      };
      final value = {
        'value_code': 'code',
        'value_label': ar ? 'قيمة' : 'Value',
      };
      final length = empty || uri.queryParameters['search'] == 'none'
          ? 0
          : count;
      final Json data;
      switch (uri.path) {
        case '/plants/':
        case '/plants/search/by-traits':
          data = {
            'count': length,
            'plants': [
              if (length > 0) item,
              for (var i = 1; i < length; i++)
                {
                  ...item,
                  'id': 'id$i',
                  'scientific_name': 'Long scientific name for layout test $i',
                  'common_name': ar
                      ? 'اسم طويل لاختبار عرض البطاقة'
                      : 'Long name for card layout test',
                },
            ],
          };
        case '/plants/traits/options':
          data = {
            'count': 2,
            'traits': [
              {
                ...trait,
                'values': [value],
              },
              {
                'trait_name': 'unsupported',
                'trait_label': 'Other',
                'values': [value],
              },
            ],
          };
        case '/plants/abc':
          if (missing) return http.Response('', 404);
          data = {
            'plant': {
              ...item,
              'family': 'Family A',
              'description': 'Sample record for testing.',
              'native_habitat': ' Sample habitat ',
              'care_instructions': noSections
                  ? 'Sample care instructions'
                  : 'Care A',
              'images': [
                if (photo != null)
                  if (approved)
                    {
                      'image_url': photo,
                      'photographer': 'Photographer',
                      'license': 'CC BY 4.0',
                      'source_url': 'https://example.org/photo',
                      'attribution': 'Resized and cropped',
                    }
                  else
                    {'image_url': photo, 'attribution': 'Photographer'},
              ],
              if (approved) ...{
                'toxicity_information': 'Harms the eyes',
                'reviewed_by': 'Reviewer',
                'reviewed_on': '2026-12-01',
                'sources': [
                  for (final fact in ['family', 'leaf_color'])
                    {
                      'fact': fact,
                      'title': 'Flora A',
                      'url': 'https://example.org/flora',
                    },
                  {
                    'fact': 'family',
                    'title': 'Unsafe',
                    'url': 'javascript:alert(1)',
                  },
                ],
              },
              'distributions': noSections
                  ? []
                  : [
                      {
                        'region_name': 'Region A',
                        'source': 'TEST_DATA',
                        'occurrence_status': 'present',
                      },
                    ],
            },
          };
        case '/plants/abc/traits':
          data = {
            'plant_id': 'abc',
            'scientific_name': 'Test A',
            'count': noSections ? 0 : 1,
            'traits': noSections
                ? []
                : [
                    {...trait, ...value},
                    if (sourced)
                      {...trait, 'value_code': 'b', 'value_label': 'B'},
                  ],
          };
        default:
          throw StateError(uri.path);
      }
      return http.Response.bytes(
        utf8.encode(jsonEncode({'language': lang, ...data})),
        200,
      );
    }),
  );
}

void main() {
  late Fixture f;
  setUp(() => f = Fixture());
  test('only supported, populated codes reach the API', () async {
    final options = await f.catalog.options('ar');
    expect(options.single.values['code'], 'قيمة');
    final data = await f.catalog.searchTraits('ar', {
      'leaf_color': 'code',
      'plant_type': '',
      'flower_color': 'a',
      'unsupported': 'x',
    });
    expect(f.requests.last.queryParameters, {
      'lang': 'ar',
      'leaf_color': 'code',
      'flower_color': 'a',
    });
    expect(data.count, 1);
    expect(data.plants.single.id, 'abc');
    expect((await f.catalog.details('en', 'abc')).regions, ['Region A']);
    expect((await f.catalog.traits('ar', 'abc')).single.values, {
      'code': 'قيمة',
    });
  });

  Future<void> start(WidgetTester tester, {double width = 360}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 780);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Lamina(catalog: f.catalog));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> openPlant(WidgetTester tester) async {
    await tap(tester, find.text('استكشف'));
    await tap(tester, find.byType(PlantCard));
  }

  testWidgets('name search, no matches, clear, failure and retry', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.byType(PlantSearch));
    expect(tester.testTextInput.hasAnyClients, isTrue);
    await tester.enterText(find.byType(TextField), '  اختبار  ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(f.requests.last.queryParameters, {'lang': 'ar', 'search': 'اختبار'});
    await tap(tester, find.byTooltip('English'));
    expect(f.requests.last.queryParameters, {'lang': 'en', 'search': 'اختبار'});
    await tester.enterText(find.byType(TextField), 'none');
    await tap(tester, find.byTooltip('Search'));
    expect(find.textContaining('No matches'), findsOneWidget);
    f.offline = true;
    await tap(tester, find.byTooltip('Clear all'));
    expect(find.text('Couldn’t load data'), findsOneWidget);
    f.offline = false;
    await tap(tester, find.text('Try again'));
    expect(find.text('Results: 1'), findsOneWidget);
    expect(f.requests.last.queryParameters, {'lang': 'en'});
  });

  testWidgets('photo identification opens from Explore and keeps the search', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.byType(PlantSearch));
    await tester.enterText(find.byType(TextField), 'none');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.textContaining('لا توجد نتائج'), findsOneWidget);
    await tap(tester, find.byTooltip('التعرّف على نبات بصورة'));
    expect(find.byType(IdentifyPage), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    expect(find.byType(IdentifyPage), findsNothing);
    expect(find.text('none'), findsOneWidget);
  });

  testWidgets('a short page starts at the top of a wide screen', (
    tester,
  ) async {
    f.offline = true;
    await start(tester, width: 1440);
    for (final icon in [Icons.search, Icons.tune]) {
      await tap(tester, find.byIcon(icon).first);
      expect(tester.getTopLeft(find.byType(LandPage)), Offset.zero);
    }
  });

  testWidgets('cards add the English name to the Arabic one', (tester) async {
    await start(tester);
    await tap(tester, find.text('استكشف'));
    final card = find.byType(PlantCard);
    Finder onCard(String name) =>
        find.descendant(of: card, matching: find.text(name));
    expect(onCard('اختبار'), findsOneWidget);
    expect(onCard('Test'), findsOneWidget);
    await tap(tester, find.byTooltip('English'));
    expect(onCard('Test'), findsOneWidget);
  });

  testWidgets('optional filters, results, details, language, removal', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('الخصائص'));
    await tap(tester, find.text('قيمة'));
    await tap(tester, find.text('مسح الكل'));
    expect(
      tester.widget<ChoiceChip>(find.byType(ChoiceChip)).selected,
      isFalse,
    );
    await tap(tester, find.text('قيمة'));
    await tap(tester, find.text('عرض النتائج'));
    expect(f.requests.last.queryParameters, {
      'lang': 'ar',
      'leaf_color': 'code',
    });
    expect(find.text('عدد النتائج: 1'), findsOneWidget);
    await tap(tester, find.byType(PlantCard));
    expect(find.byType(PlantPage), findsOneWidget);
    await tap(tester, find.byTooltip('English'));
    expect(find.text('Family: Family A'), findsOneWidget);
    expect(
      find.text('A verified description is not yet available.'),
      findsOneWidget,
    );
    expect(find.text('Color'), findsOneWidget);
    expect(find.text('Value'), findsOneWidget);
    await tap(tester, find.text('Care'));
    expect(find.text('Care A'), findsOneWidget);
    await tap(tester, find.text('Regional records'));
    expect(find.text('Region A'), findsOneWidget);
    expect(find.textContaining('do not confirm'), findsOneWidget);
    expect(find.textContaining('present'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Color: Value'), findsOneWidget);
    await tap(tester, find.text('Color: Value'));
    expect(f.requests.last.queryParameters, {'lang': 'en'});
    await tap(tester, find.text('Edit filters'));
    expect(
      tester.widget<ChoiceChip>(find.byType(ChoiceChip)).selected,
      isFalse,
    );
  });

  for (final width in [360.0, 390.0, 430.0, 768.0, 1280.0]) {
    testWidgets('responsive discovery at $width in both languages', (
      tester,
    ) async {
      f.count = 3;
      await start(tester, width: width);
      final cards = find.byType(PlantCard);
      await tap(tester, find.text('استكشف'));
      for (final locale in ['ar', 'en']) {
        if (locale == 'en') await tap(tester, find.byTooltip('English'));
        expect(cards, findsNWidgets(3));
        expect(tester.getSize(cards.first), tester.getSize(cards.at(1)));
        final positions = List.generate(
          3,
          (i) => tester.getTopLeft(cards.at(i)),
        );
        expect(
          positions[0].dx,
          locale == 'ar'
              ? greaterThan(positions[1].dx)
              : lessThan(positions[1].dx),
        );
        expect(positions[0].dy == positions[2].dy, width >= 768);
        final card = tester.getSize(cards.first);
        expect(card.height, greaterThan(card.width));
        expect(card.height, lessThan(340));
        final wide = width >= 1000;
        final bar = find.byType(NavigationBar);
        final rail = find.byType(NavigationRail);
        expect(bar, wide ? findsNothing : findsOneWidget);
        expect(rail, wide ? findsOneWidget : findsNothing);
        if (wide) {
          expect(
            tester.getCenter(rail).dx,
            locale == 'ar' ? greaterThan(width / 2) : lessThan(width / 2),
          );
        } else {
          expect(tester.getBottomRight(bar).dy, lessThanOrEqualTo(780));
        }
        expect(tester.takeException(), isNull);
      }
      f.count = 1;
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(cards, findsOneWidget);
      expect(tester.getSize(cards).height, lessThan(340));
      await tap(tester, cards);
      expect(
        tester.getSize(find.byType(PlantPhoto)).height,
        greaterThan(780 / 2),
      );
      expect(find.text('Demo data awaiting scientific review'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'placeholder fields and empty sections are hidden in both languages',
    (tester) async {
      f.noSections = true;
      await start(tester);
      await openPlant(tester);
      expect(find.textContaining('لا يتوفر وصف موثّق'), findsOneWidget);
      expect(find.textContaining('بانتظار المراجعة العلمية'), findsOneWidget);
      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.textContaining('Sample'), findsNothing);
      await tap(tester, find.byTooltip('English'));
      expect(find.textContaining('A verified description'), findsOneWidget);
      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.textContaining('Sample'), findsNothing);
    },
  );

  testWidgets('cards and details show the same photo, details credit it', (
    tester,
  ) async {
    f.photo = '/photos/a.webp';
    await start(tester);
    await tap(tester, find.text('استكشف'));
    final url = Uri.base.resolve('/photos/a.webp').toString();
    final photo = find.byType(PlantPhoto);
    String loaded() {
      final image = find.descendant(of: photo, matching: find.byType(Image));
      return (tester.widget<Image>(image).image as NetworkImage).url;
    }

    expect(tester.widget<PlantPhoto>(photo).url, url);
    expect(loaded(), Uri.base.resolve('/photos/small/a.webp').toString());
    await tap(tester, find.byType(PlantCard));
    expect(tester.widget<PlantPhoto>(photo).url, url);
    expect(loaded(), url);
    expect(find.text('Photographer'), findsOneWidget);
    // Test requests for images fail, so the placeholder must take over.
    expect(find.bySemanticsLabel('لا تتوفر صورة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('approved plant shows its review, sources and photo license', (
    tester,
  ) async {
    f.approved = true;
    f.photo = '/photos/a.webp';
    await start(tester);
    await tap(tester, find.text('استكشف'));
    final notice = find.textContaining('بيانات تجريبية');
    expect(notice, findsNothing);
    await tap(tester, find.byType(PlantCard));
    expect(notice, findsNothing);
    expect(find.textContaining('مراجعة علمية: Reviewer'), findsOneWidget);
    expect(find.text('الفصيلة، لون الأوراق'), findsOneWidget);
    expect(find.text('Unsafe'), findsNothing);
    expect(find.text('تصوير: Photographer'), findsOneWidget);
    expect(find.text('الترخيص: CC BY 4.0'), findsOneWidget);
    expect(find.text('غُيّر حجم الصورة وقُصّت أطرافها'), findsOneWidget);
    expect(find.text('Resized and cropped'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Harms the eyes')).dy,
      lessThan(tester.getTopLeft(find.text('العناية')).dy),
    );
    expect(
      tester.widgetList<Link>(find.byType(Link)).map((link) => '${link.uri}'),
      ['https://example.org/flora', 'https://example.org/photo'],
    );
    await tap(tester, find.byTooltip('English'));
    expect(
      find.text('Scientific review: Reviewer, Dec 1, 2026'),
      findsOneWidget,
    );
    expect(find.text('Resized and cropped'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sourced plant is never shown as demo or reviewed', (
    tester,
  ) async {
    f.sourced = true;
    await start(tester);
    await tap(tester, find.text('استكشف'));
    final notice = find.text('موثّق بالمصادر، ولم يراجعه مختص بعد');
    expect(notice, findsOneWidget);
    await tap(tester, find.byType(PlantCard));
    expect(notice, findsOneWidget);
    expect(find.textContaining('بيانات تجريبية'), findsNothing);
    expect(find.byIcon(Icons.verified_outlined), findsNothing);
    expect(find.text('قيمة، B'), findsOneWidget);
    await tap(tester, find.byTooltip('English'));
    expect(
      find.text('Sourced, not yet reviewed by a specialist'),
      findsOneWidget,
    );
  });

  testWidgets('empty filter results can be cleared and use localized counts', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('الخصائص'));
    await tap(tester, find.byType(ChoiceChip));
    final choice = tester.widget<ChoiceChip>(find.byType(ChoiceChip));
    expect(choice.selected, isTrue);
    expect(choice.showCheckmark, isTrue);
    f.empty = true;
    await tap(tester, find.text('عرض النتائج'));
    expect(find.text('عدد النتائج: 0'), findsOneWidget);
    expect(find.textContaining('إزالة إحدى الخصائص'), findsOneWidget);
    await tap(tester, find.byTooltip('English'));
    expect(find.text('Results: 0'), findsOneWidget);
    expect(find.text('No matches. Try removing a trait.'), findsOneWidget);
    expect(
      tester.getSize(find.byTooltip('Remove Color: Value')).height,
      greaterThanOrEqualTo(48),
    );
    f.empty = false;
    await tap(tester, find.text('Clear all'));
    expect(f.requests.last.queryParameters, {'lang': 'en'});
    expect(find.text('Results: 1'), findsOneWidget);
  });

  testWidgets('resizing keeps the selected trait', (tester) async {
    await start(tester, width: 1100);
    await tap(tester, find.text('الخصائص'));
    await tap(tester, find.byType(ChoiceChip));
    tester.view.physicalSize = const Size(900, 780);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.widget<ChoiceChip>(find.byType(ChoiceChip)).selected, isTrue);
  });

  testWidgets('Tab goes through the side navigation before the page', (
    tester,
  ) async {
    await start(tester, width: 1280);
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = primaryFocus!.context!;
      expect(
        focused.findAncestorWidgetOfExactType<NavigationRail>(),
        isNotNull,
      );
    }
  });

  testWidgets('keyboard focus and activation on Home', (tester) async {
    await start(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byTooltip('العربية'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byType(Explore), findsOneWidget);
  });

  testWidgets('typing on Home stays there until the search is sent', (
    tester,
  ) async {
    await start(tester);
    tester.view.physicalSize = const Size(414, 852);
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    final place = tester.getRect(field);
    await tester.tap(field);
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 364);
    await tester.pumpAndSettle();
    expect(find.byType(Explore), findsNothing);
    expect(tester.getRect(field), place);

    await tester.enterText(field, ' اختبار ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(f.requests.last.queryParameters, {'lang': 'ar', 'search': 'اختبار'});
    expect(tester.widget<TextField>(field).controller!.text, 'اختبار');
    final explorePlace = tester.getRect(field);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(tester.getRect(field), explorePlace);
  });

  testWidgets('a short screen keeps the focused search above the keyboard', (
    tester,
  ) async {
    await start(tester);
    tester.view.physicalSize = const Size(896, 414);
    await tester.pumpAndSettle();
    for (final page in ['الرئيسية', 'استكشف']) {
      await tap(tester, find.text(page).last);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThan(414 - 200),
      );
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
    }
  });

  testWidgets('an empty search on Home shows every plant', (tester) async {
    await start(tester);
    await tester.tap(find.byType(PlantSearch));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(f.requests.last.queryParameters, {'lang': 'ar'});
    expect(find.byType(PlantCard), findsOneWidget);
  });

  testWidgets('a plant in the walk handles missing details and retries', (
    tester,
  ) async {
    await start(tester);
    f.missing = true;
    await tester.tap(find.text('اختبار'));
    await tester.pumpAndSettle();
    expect(find.text('لم يُعثر على النبات'), findsOneWidget);
    f.missing = false;
    await tap(tester, find.text('إعادة المحاولة'));
    expect(find.byType(PlantPhoto), findsOneWidget);
    expect(f.requests.last.path, '/plants/abc/traits');
  });
}
