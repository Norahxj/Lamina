import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamina/catalog.dart';
import 'package:lamina/components.dart';
import 'package:lamina/main.dart';

void main() {
  test('catalog uses language, decodes UTF-8 and limits preview', () async {
    final catalog = Catalog(
      MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/plants/');
        expect(request.url.queryParameters, {'lang': 'ar'});
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'language': 'ar',
              'count': 3,
              'plants': [
                {'id': '1', 'scientific_name': 'A', 'common_name': 'اختبار'},
                {'id': '2', 'scientific_name': 'B'},
                {'id': '3', 'scientific_name': 'C'},
              ],
            }),
          ),
          200,
        );
      }),
    );
    final rows = await catalog.preview('ar');
    expect(rows.map((p) => p.scientificName), ['A', 'B']);
    expect(rows.map((p) => p.commonName), ['اختبار', null]);
  });

  test('empty English catalog returns an empty preview', () async {
    final catalog = Catalog(
      MockClient((request) async {
        expect(request.url.queryParameters, {'lang': 'en'});
        return http.Response('{"language":"en","count":0,"plants":[]}', 200);
      }),
    );
    expect(await catalog.preview('en'), isEmpty);
  });

  test('inconsistent catalog is an error, not an empty preview', () async {
    final catalog = Catalog(
      MockClient(
        (_) async =>
            http.Response('{"language":"ar","count":1,"plants":[]}', 200),
      ),
    );
    await expectLater(catalog.preview('ar'), throwsFormatException);
  });

  for (final width in [320.0, 360.0, 390.0, 768.0, 1280.0]) {
    testWidgets('localized preview and direction at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      final languages = <String>[];
      await tester.pumpWidget(
        Lamina(
          load: (lang) async {
            languages.add(lang);
            return [
              Plant('A', lang == 'ar' ? 'اختبار' : 'Test', id: '1'),
              const Plant('B', null, id: '2'),
            ];
          },
        ),
      );
      await tester.pumpAndSettle();
      TextDirection direction() =>
          Directionality.of(tester.element(find.byType(PlantSearch)));
      void checkSunflower() {
        final flower = find.byKey(const ValueKey('welcomeSunflower'));
        expect(tester.widget<CustomPaint>(flower).painter, isNotNull);
        final rtl = direction() == TextDirection.rtl;
        final word = find.text(rtl ? 'اليوم؟' : 'today?');
        expect(
          tester.getCenter(flower).dy,
          closeTo(tester.getCenter(word).dy, 1),
        );
        expect(
          tester.getCenter(flower).dx,
          rtl
              ? lessThan(tester.getRect(word).left)
              : greaterThan(tester.getRect(word).right),
        );
      }

      expect(direction(), TextDirection.rtl);
      checkSunflower();
      expect(find.byType(PlantCard), findsNWidgets(2));
      expect(find.text('اختبار'), findsOneWidget);
      expect(find.text('قريبًا'), findsOneWidget);
      await tester.tap(find.byTooltip('English'));
      await tester.pumpAndSettle();
      expect(direction(), TextDirection.ltr);
      checkSunflower();
      expect(find.text('Test'), findsOneWidget);
      expect(languages, ['ar', 'en']);
      await tester.tap(find.byTooltip('العربية'));
      await tester.pumpAndSettle();
      expect(direction(), TextDirection.rtl);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('large text on a narrow screen', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(Lamina(load: (_) async => []));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('English'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Learn and Saudi shortcuts explain pending content', (
    tester,
  ) async {
    await tester.pumpWidget(Lamina(load: (_) async => []));
    await tester.pumpAndSettle();
    for (final (label, note) in [
      ('نباتات السعودية', 'نعمل على توثيق'),
      ('تعلّم', 'نجهّز مقالات'),
    ]) {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.textContaining(note), findsOneWidget);
      expect(find.text('قريبًا'), findsOneWidget);
      await tester.tap(find.text('استكشف النباتات'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PlantSearch), findsOneWidget);
    }
  });

  testWidgets('loading cards fit large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Lamina(load: (_) => Completer<List<Plant>>().future),
    );
    await tester.pump();
    final rows = tester.widget<CardRows>(
      find.descendant(
        of: find.byType(PlantGridSkeleton),
        matching: find.byType(CardRows),
      ),
    );
    expect(rows.columns, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading, failure, retry and empty catalog', (tester) async {
    final request = Completer<List<Plant>>();
    var calls = 0;
    await tester.pumpWidget(
      Lamina(load: (_) => calls++ == 0 ? request.future : Future.value([])),
    );
    await tester.pump();
    expect(find.byType(PlantGridSkeleton), findsOneWidget);
    expect(find.bySemanticsLabel('جارٍ تحميل النباتات'), findsOneWidget);
    request.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(find.text('تعذّر تحميل النباتات'), findsOneWidget);
    await tester.ensureVisible(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.text('لا تتوفر نباتات حاليًا'), findsOneWidget);
  });
}
