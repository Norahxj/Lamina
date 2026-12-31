import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamina/catalog.dart';
import 'package:lamina/components.dart';
import 'package:lamina/main.dart';

const _juniper = {
  'id': 'juniper',
  'scientific_name': 'Juniperus procera',
  'common_name': 'العرعر',
  'review_status': 'sourced',
  'habitats': ['mountains'],
};
const _arak = {
  'id': 'arak',
  'scientific_name': 'Salvadora persica',
  'common_name': 'الأراك',
  'review_status': 'sourced',
  'habitats': ['coasts', 'valleys'],
};

void main() {
  late List<Uri> requests;
  late List<Map<String, Object>> plants;
  late List<Map<String, Object>> seasons;

  Json answer(Uri uri) {
    if (uri.path == '/plants/arak/traits') return {'traits': []};
    if (uri.path == '/plants/arak') {
      return {
        'plant': {..._arak, 'uses': 'المسواك', 'seasons': seasons},
      };
    }
    final habitat = uri.queryParameters['habitat'];
    final found = [
      for (final plant in plants)
        if (habitat == null || (plant['habitats'] as List).contains(habitat))
          plant,
    ];
    return {'count': found.length, 'plants': found};
  }

  setUp(() {
    requests = [];
    plants = [_juniper, _arak];
    seasons = [];
  });

  Future<void> start(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.reset);
    final client = MockClient((request) async {
      requests.add(request.url);
      final language = request.url.queryParameters['lang'];
      final body = {'language': language, ...answer(request.url)};
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    });
    await tester.pumpWidget(Lamina(catalog: Catalog(client)));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('each landscape with plants opens its own list', (tester) async {
    await start(tester);
    await tap(tester, find.text('نباتات السعودية'));

    expect(find.text('الجبال'), findsOneWidget);
    expect(find.text('الأودية'), findsOneWidget);
    expect(find.text('السواحل والسبخات'), findsOneWidget);
    expect(find.text('الرمال'), findsNothing);
    expect(find.text('نبات واحد'), findsNWidgets(3));

    await tap(tester, find.text('الأودية'));
    expect(requests.last.queryParameters, {'lang': 'ar', 'habitat': 'valleys'});
    expect(find.text('الأراك'), findsOneWidget);
    expect(find.text('العرعر'), findsNothing);

    await tap(tester, find.byTooltip('English'));
    expect(find.text('Valleys'), findsOneWidget);
    expect(find.text('1 plant'), findsOneWidget);
    expect(
      requests.map((uri) => uri.queryParameters),
      contains(equals({'lang': 'en', 'habitat': 'valleys'})),
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Saudi plants'), findsOneWidget);
  });

  testWidgets('plants without a landscape leave an empty state', (
    tester,
  ) async {
    plants = [
      {..._arak}..remove('habitats'),
    ];
    await start(tester);
    await tap(tester, find.text('نباتات السعودية'));

    expect(find.text('لا تتوفر نباتات حاليًا'), findsOneWidget);
  });

  testWidgets('seasons are grouped by place and can cross the year', (
    tester,
  ) async {
    seasons = [
      {
        'kind': 'flowering',
        'place': 'الباحة',
        'months': [1, 2, 6, 11, 12],
      },
      {
        'kind': 'flowering',
        'place': 'المملكة',
        'months': [for (var month = 1; month <= 12; month++) month],
      },
      {
        'kind': 'planting',
        'place': 'المملكة',
        'months': [10],
      },
    ];
    await start(tester);
    await tap(tester, find.widgetWithText(PlantCard, 'الأراك'));

    expect(find.text('الإزهار في الباحة'), findsOneWidget);
    expect(find.text('يونيو، نوفمبر إلى فبراير'), findsOneWidget);
    expect(find.text('طوال العام'), findsOneWidget);
    expect(find.text('الزراعة في المملكة'), findsOneWidget);
    expect(find.text('أكتوبر'), findsOneWidget);
    expect(find.text('المسواك'), findsOneWidget);
  });

  testWidgets('landscapes and seasons fit large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    seasons = [
      {
        'kind': 'flowering',
        'place': 'روضة خريم شمال شرق الرياض',
        'months': [3, 4],
      },
    ];
    await start(tester);
    await tap(tester, find.text('نباتات السعودية'));
    await tap(tester, find.text('السواحل والسبخات'));
    await tap(tester, find.text('الأراك'));

    expect(find.text('مارس إلى أبريل'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a plant without seasons has no season section', (tester) async {
    await start(tester);
    await tap(tester, find.widgetWithText(PlantCard, 'الأراك'));

    expect(find.text('الاستخدامات'), findsOneWidget);
    expect(find.text('الموسم'), findsNothing);
  });
}
