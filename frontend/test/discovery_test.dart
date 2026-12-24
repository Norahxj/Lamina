import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamina/catalog.dart';
import 'package:lamina/components.dart';
import 'package:lamina/main.dart';

class Fixture {
  final requests = <Uri>[];
  bool offline = false;
  bool missing = false;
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
      };
      final trait = {
        'trait_name': 'leaf_color',
        'trait_label': ar ? 'اللون' : 'Color',
      };
      final value = {
        'value_code': 'code',
        'value_label': ar ? 'قيمة' : 'Value',
      };
      final empty = uri.queryParameters['search'] == 'none';
      final Json data;
      switch (uri.path) {
        case '/plants/':
        case '/plants/search/by-traits':
          data = {
            'count': empty ? 0 : 1,
            'plants': empty ? [] : [item],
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
              'description': null,
              'care_instructions': 'Care A',
              'images': [],
              'distributions': [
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
            'count': 1,
            'traits': [
              {...trait, ...value},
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
    expect((await f.catalog.traits('ar', 'abc')).single.value, 'قيمة');
  });

  Future<void> start(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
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

  testWidgets('name search, no matches, clear, failure and retry', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.byType(PlantSearch));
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

  testWidgets('optional filters, results, details, language, removal', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('البحث بالخصائص'));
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
    expect(find.text('تفاصيل النبات'), findsOneWidget);
    await tap(tester, find.byTooltip('English'));
    expect(find.text('Family: Family A'), findsOneWidget);
    expect(find.text('No description available yet'), findsOneWidget);
    await tap(tester, find.text('Traits'));
    expect(find.text('Color: Value'), findsOneWidget);
    await tap(tester, find.text('Regional records'));
    expect(find.textContaining('Region A'), findsOneWidget);
    expect(find.textContaining('present'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Color: Value'), findsOneWidget);
    await tap(tester, find.byIcon(Icons.cancel));
    expect(f.requests.last.queryParameters, {'lang': 'en'});
    await tap(tester, find.text('Edit filters'));
    expect(
      tester.widget<ChoiceChip>(find.byType(ChoiceChip)).selected,
      isFalse,
    );
  });

  testWidgets('Home card handles missing details and retries', (tester) async {
    await start(tester);
    f.missing = true;
    await tap(tester, find.byType(PlantCard));
    expect(find.text('لم يُعثر على النبات'), findsOneWidget);
    f.missing = false;
    await tap(tester, find.text('إعادة المحاولة'));
    expect(find.byType(PlantPhoto), findsOneWidget);
    expect(f.requests.last.path, '/plants/abc/traits');
  });
}
