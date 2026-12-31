import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:lamina/catalog.dart';
import 'package:lamina/identify.dart';
import 'package:lamina/main.dart';

final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class FakePicker extends ImagePickerPlatform {
  Uint8List? next = png;
  final sources = <ImageSource>[];

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    final bytes = next;
    return bytes == null ? null : XFile.fromData(bytes);
  }
}

void main() {
  late FakePicker picker;
  setUp(() => ImagePickerPlatform.instance = picker = FakePicker());

  Future<void> openPage(WidgetTester tester, Identifier identifier) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Lamina(load: (_) async => [], identifier: identifier),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('التعرّف على نبات بصورة'));
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String label) async {
    await tester.runAsync(() async {
      await tester.tap(find.text(label));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('photo is sent only after tapping identify', (tester) async {
    var sent = 0;
    await openPage(tester, (_, _) async {
      sent++;
      return [];
    });
    expect(find.text('تعرّف على النبات'), findsNothing);
    await pick(tester, 'التقاط صورة');
    expect(picker.sources, [ImageSource.camera]);
    expect(find.bySemanticsLabel('الصورة التي اخترتها'), findsOneWidget);
    expect(find.textContaining('Pl@ntNet'), findsOneWidget);
    expect(sent, 0);

    await tester.tap(find.byTooltip('English'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('The photo you chose'), findsOneWidget);
    await tester.tap(find.text('Identify plant'));
    await tester.pumpAndSettle();
    expect(sent, 1);
  });

  testWidgets('limit message differs from a failed request', (tester) async {
    await openPage(tester, (_, _) async => throw IdentificationLimitReached());
    await pick(tester, 'اختيار صورة');
    await tester.tap(find.text('تعرّف على النبات'));
    await tester.pumpAndSettle();
    expect(find.textContaining('الحد المسموح'), findsOneWidget);
  });

  test('request sends the photo and reads candidates', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/plants/identify');
      expect(request.url.queryParameters, {'lang': 'ar'});
      expect(request.headers['Content-Type'], 'image/png');
      expect(request.bodyBytes, png);
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'candidates': [
              {
                'scientific_name': 'Test A',
                'common_name': 'اختبار',
                'score': 0.5,
                'plant_id': 'abc',
              },
              {
                'scientific_name': 'Test B',
                'common_name': null,
                'score': 0,
                'plant_id': null,
              },
            ],
          }),
        ),
        200,
      );
    });
    final candidates = await requestCandidates(client, png, 'ar');
    expect(candidates.first.plant!.id, 'abc');
    expect(candidates.first.commonName, 'اختبار');
    expect(candidates.last.plant, isNull);
  });

  test('limit and service failures are separate errors', () async {
    Future<List<Candidate>> respond(int status) => requestCandidates(
      MockClient((_) async => http.Response('{}', status)),
      png,
      'en',
    );
    await expectLater(respond(429), throwsA(isA<IdentificationLimitReached>()));
    await expectLater(respond(503), throwsA(isA<http.ClientException>()));
  });

  testWidgets('invalid file is rejected and cancelling keeps the photo', (
    tester,
  ) async {
    await openPage(tester, (_, _) async => []);
    picker.next = utf8.encode('not an image');
    await pick(tester, 'اختيار صورة');
    expect(find.textContaining('تعذّر فتح الصورة'), findsOneWidget);
    picker.next = png;
    await pick(tester, 'اختيار صورة');
    expect(find.textContaining('تعذّر فتح الصورة'), findsNothing);
    picker.next = null;
    await pick(tester, 'اختيار صورة');
    expect(find.bySemanticsLabel('الصورة التي اخترتها'), findsOneWidget);
  });

  testWidgets('failure, retry, ranked candidates and a new photo', (
    tester,
  ) async {
    final first = Completer<List<Candidate>>();
    var calls = 0;
    await openPage(tester, (photo, language) {
      expect(photo, png);
      expect(language, 'ar');
      return calls++ == 0
          ? first.future
          : Future.value([
              (
                scientificName: 'Test A',
                commonName: 'اختبار',
                score: 0.614,
                plant: const Plant('Test A', 'اختبار', id: 'abc'),
              ),
              (
                scientificName: 'Test B',
                commonName: null,
                score: 0.2,
                plant: null,
              ),
            ]);
    });
    await pick(tester, 'اختيار صورة');
    await tester.tap(find.text('تعرّف على النبات'));
    await tester.pump();
    expect(find.text('جارٍ التعرّف على النبات…'), findsOneWidget);
    first.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.text('درجة الثقة: 61٪'), findsOneWidget);
    expect(find.text('غير موجود في دليل Lamina حاليًا'), findsOneWidget);
    expect(find.text('عرض تفاصيل النبات'), findsOneWidget);
    expect(find.textContaining('وقد تخطئ'), findsOneWidget);
    await pick(tester, 'اختيار صورة');
    expect(find.text('نباتات محتملة'), findsNothing);
  });

  testWidgets('no candidates suggests a clearer photo', (tester) async {
    await openPage(tester, (_, _) async => []);
    await pick(tester, 'اختيار صورة');
    await tester.tap(find.text('تعرّف على النبات'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لم نجد نباتًا مطابقًا'), findsOneWidget);
  });

  testWidgets('large text on a narrow screen', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openPage(tester, (_, _) async => []);
    tester.view.physicalSize = const Size(320, 720);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
