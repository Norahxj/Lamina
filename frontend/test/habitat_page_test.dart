import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamina/catalog.dart';
import 'package:lamina/components.dart';
import 'package:lamina/land_strip.dart';
import 'package:lamina/main.dart';
import 'package:lamina/photo_tile.dart';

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
const _landscape = {
  'trait_name': 'habitat',
  'trait_label': 'البيئة',
  'values': [
    {'value_code': 'coasts', 'value_label': 'السواحل والسبخات'},
    {'value_code': 'valleys', 'value_label': 'الأودية'},
  ],
};

void main() {
  late List<Uri> requests;
  late List<Map<String, Object>> plants;
  late List<Map<String, Object>> seasons;

  Json answer(Uri uri) {
    if (uri.path == '/plants/arak/traits') {
      return {
        'traits': [
          for (final value in _landscape['values'] as List)
            {..._landscape, ...value as Map<String, String>},
        ],
      };
    }
    if (uri.path == '/plants/traits/options') {
      return {
        'traits': [_landscape],
      };
    }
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

  Future<void> visit(WidgetTester tester, String land) async {
    await tester.tap(
      find.descendant(of: find.byType(LandStrip), matching: find.text(land)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a land opens the full list of its plants', (tester) async {
    await start(tester);
    await visit(tester, 'الأودية');
    await tester.tap(find.text('عرض الكل').hitTestable());
    await tester.pumpAndSettle();
    expect(requests.last.queryParameters, {'lang': 'ar', 'habitat': 'valleys'});
    expect(find.text('الأودية'), findsOneWidget);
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
    expect(find.byType(LandStrip), findsOneWidget);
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
    await visit(tester, 'الأودية');
    await tester.tap(find.text('الأراك').hitTestable());
    await tester.pumpAndSettle();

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
    await visit(tester, 'السواحل');
    await tap(tester, find.text('عرض الكل').last);
    await tap(tester, find.widgetWithText(PlantCard, 'الأراك'));

    expect(find.text('مارس إلى أبريل'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a plant without seasons has no season section', (tester) async {
    await start(tester);
    await visit(tester, 'الأودية');
    await tester.tap(find.text('الأراك').hitTestable());
    await tester.pumpAndSettle();

    expect(find.text('الاستخدامات'), findsOneWidget);
    expect(find.text('الموسم'), findsNothing);
  });

  Finder landPhoto(String land) =>
      find.image(AssetImage('assets/lands/$land.webp'));

  testWidgets('a plant leads to the lands it grows in', (tester) async {
    await start(tester);
    await visit(tester, 'الأودية');
    await tester.tap(find.text('الأراك').hitTestable());
    await tester.pumpAndSettle();
    final title = tester.getRect(find.text('الأراك'));
    final note = tester.getRect(find.text('Salvadora persica'));
    expect(note.top - title.bottom, greaterThan(8));

    await tap(tester, find.widgetWithText(PhotoTile, 'السواحل والسبخات'));
    expect(requests.last.queryParameters, {'lang': 'ar', 'habitat': 'coasts'});
    expect(find.text('السواحل'), findsOneWidget);
  });

  testWidgets('choosing a land changes the photo and filters plants', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('الخصائص'));
    await tester.pumpAndSettle();
    expect(landPhoto('valleys'), findsOneWidget);

    await tap(tester, find.widgetWithText(PhotoTile, 'الأودية'));
    expect(landPhoto('valleys'), findsNWidgets(2));
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    await tap(tester, find.text('عرض النتائج'));
    expect(requests.last.queryParameters, {'lang': 'ar', 'habitat': 'valleys'});
    expect(find.text('البيئة: الأودية'), findsOneWidget);
  });

  testWidgets('the photo moves slower than the page unless motion is reduced', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    for (final (still, moved) in [(false, -65.0), (true, -100.0)]) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: still);
      await start(tester);
      tester.view.physicalSize = const Size(360, 480);
      await tester.pumpAndSettle();
      await tester.tap(find.text('الخصائص'));
      await tester.pumpAndSettle();
      final photo = landPhoto('coasts').first;
      final before = tester.getTopLeft(photo).dy;
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(100);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(photo).dy - before, closeTo(moved, 1));
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final size in const [Size(320, 568), Size(844, 390), Size(1280, 720)]) {
    testWidgets('every tab fits $size with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester);
      tester.view.physicalSize = size;
      for (final language in ['English', 'العربية']) {
        for (final icon in [
          Icons.tune,
          Icons.menu_book_outlined,
          Icons.search,
        ]) {
          await tester.tap(find.byIcon(icon).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.tap(find.byTooltip(language));
        await tester.pumpAndSettle();
      }
    });
  }
}
