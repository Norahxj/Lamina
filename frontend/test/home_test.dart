import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamina/catalog.dart';
import 'package:lamina/components.dart';
import 'package:lamina/land_strip.dart';
import 'package:lamina/main.dart';

const _juniper = Plant(
  'Juniperus procera',
  'العرعر',
  id: 'juniper',
  habitats: ['mountains'],
);
const _arak = Plant(
  'Salvadora persica',
  'الأراك',
  id: 'arak',
  habitats: ['coasts', 'valleys'],
);

void main() {
  test('catalog uses language, decodes UTF-8 and keeps landscapes', () async {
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
                {
                  'id': '1',
                  'scientific_name': 'A',
                  'common_name': 'اختبار',
                  'habitats': ['sands'],
                },
                {'id': '2', 'scientific_name': 'B'},
                {'id': '3', 'scientific_name': 'C'},
              ],
            }),
          ),
          200,
        );
      }),
    );
    final rows = await catalog.plants('ar');
    expect(rows.map((p) => p.scientificName), ['A', 'B', 'C']);
    expect(rows.map((p) => p.commonName), ['اختبار', null, null]);
    expect(rows.first.habitats, ['sands']);
  });

  test('inconsistent catalog is an error, not an empty list', () async {
    final catalog = Catalog(
      MockClient(
        (_) async =>
            http.Response('{"language":"ar","count":1,"plants":[]}', 200),
      ),
    );
    await expectLater(catalog.plants('ar'), throwsFormatException);
  });

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool still = false,
    Future<List<Plant>> Function(String)? load,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: still);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      Lamina(load: load ?? (_) async => [_juniper, _arak]),
    );
    await tester.pump();
  }

  Finder stop(String name) =>
      find.descendant(of: find.byType(LandStrip), matching: find.text(name));

  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(390, 844),
    Size(844, 390),
    Size(768, 1024),
    Size(1280, 720),
  ]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('the walk fits $size with text at $textScale', (
        tester,
      ) async {
        await start(tester, size: size, textScale: textScale);
        await tester.pumpAndSettle();
        for (final language in ['English', 'العربية']) {
          for (final i in [1, 2, 3, 4, 0]) {
            await tester.tap(
              find
                  .descendant(
                    of: find.byType(LandStrip),
                    matching: find.byType(InkWell),
                  )
                  .at(i),
            );
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
          await tester.tap(find.byTooltip(language));
          await tester.pumpAndSettle();
        }
      });
    }
  }

  testWidgets('each land shows its own plants and opens them', (tester) async {
    await start(tester);
    await tester.pumpAndSettle();
    expect(find.text('الأراك'), findsNothing);
    expect(find.text('لا تتوفر نباتات حاليًا').hitTestable(), findsOneWidget);

    await tester.tap(stop('الأودية'));
    await tester.pumpAndSettle();
    expect(find.text('الأراك').hitTestable(), findsOneWidget);
    expect(find.text('العرعر').hitTestable(), findsNothing);

    await tester.tap(stop('الجبال'));
    await tester.pumpAndSettle();
    expect(find.text('العرعر').hitTestable(), findsOneWidget);
    expect(find.text('الأراك').hitTestable(), findsNothing);
  });

  testWidgets('a land shows eight plants and links to the rest', (
    tester,
  ) async {
    await start(
      tester,
      load: (_) async => [
        for (var i = 1; i <= 9; i++)
          Plant('Plant $i', null, id: '$i', habitats: const ['sands']),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('Plant 8'), findsOneWidget);
    expect(find.text('Plant 9'), findsNothing);
    expect(find.text('عرض الكل'), findsOneWidget);
  });

  testWidgets('the walk goes east to west in both languages', (tester) async {
    await start(tester);
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(stop('الرمال')).dx,
      greaterThan(tester.getCenter(stop('السواحل')).dx),
    );
    await tester.tap(find.byTooltip('English'));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(stop('Sands')).dx,
      greaterThan(tester.getCenter(stop('Coasts')).dx),
    );
  });

  testWidgets('the keyboard reaches plants in later lands', (tester) async {
    await start(tester);
    await tester.pumpAndSettle();
    final reached = <String>[];
    for (var i = 0; i < 19; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final place = primaryFocus!.context!;
      final words = find.descendant(
        of: find.byElementPredicate((element) => element == place),
        matching: find.byType(Text),
      );
      expect(
        words.hitTestable().evaluate(),
        hasLength(words.evaluate().length),
      );
      if (words.evaluate().isEmpty) continue;
      reached.add(tester.widget<Text>(words.last).data!);
    }
    expect(reached.where((words) => !words.startsWith('الصورة')), [
      'ابحث عن نبات باسمه…',
      'الأراك',
      'عرض الكل',
      'العرعر',
      'عرض الكل',
      'الأراك',
      'عرض الكل',
      'الرمال',
      'السهول',
      'الأودية',
      'الجبال',
      'السواحل',
    ]);
  });

  testWidgets('reduced motion jumps straight to a land', (tester) async {
    await start(tester, still: true);
    await tester.pump();
    await tester.tap(stop('الجبال'));
    await tester.pump();
    expect(find.text('العرعر').hitTestable(), findsOneWidget);
  });

  testWidgets('the logo follows the language and the page', (tester) async {
    Finder name(String file) =>
        find.image(AssetImage('assets/logo/$file.webp'));
    await tester.pumpWidget(Lamina(load: (_) async => []));
    await tester.pumpAndSettle();
    expect(name('ar_light'), findsOneWidget);

    await tester.tap(find.byTooltip('English'));
    await tester.pumpAndSettle();
    expect(name('en_light'), findsOneWidget);

    await tester.tap(find.text('Learn'));
    await tester.pumpAndSettle();
    expect(name('en_dark'), findsOneWidget);
    expect(find.bySemanticsLabel('Lamina'), findsOneWidget);
  });

  testWidgets('Learn explains pending content', (tester) async {
    await tester.pumpWidget(Lamina(load: (_) async => []));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تعلّم'));
    await tester.pumpAndSettle();
    expect(find.textContaining('نجهّز مقالات'), findsOneWidget);
    expect(find.text('قريبًا'), findsOneWidget);
    await tester.tap(find.text('استكشف النباتات'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PlantSearch), findsOneWidget);
  });

  testWidgets('loading, failure, retry and empty catalog', (tester) async {
    final request = Completer<List<Plant>>();
    var calls = 0;
    await start(
      tester,
      load: (_) => calls++ == 0 ? request.future : Future.value([]),
    );
    expect(find.bySemanticsLabel('جارٍ تحميل النباتات'), findsWidgets);
    request.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(find.text('تعذّر تحميل النباتات').hitTestable(), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('لا تتوفر نباتات حاليًا').hitTestable(), findsOneWidget);
  });
}
