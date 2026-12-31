import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_config.dart';

enum ReviewStatus { demo, sourced, approved }

typedef Json = Map<String, dynamic>;
typedef PlantList = ({int count, List<Plant> plants});
typedef TraitOption = ({String code, String label, Map<String, String> values});
typedef Trait = ({String label, String value});
typedef Season = ({String kind, String place, List<int> months});
typedef Source = ({String fact, String title, Uri url});
typedef Photo = ({
  String url,
  String? credit,
  String? photographer,
  String? license,
  Uri? source,
});

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

// Seed text may also arrive as the fallback for a missing translation.
final _placeholder = RegExp(
  r'^(?:(?:sample|demo|test) (?:record(?: for testing)?|description|habitat|care instructions|toxicity(?: information)?|data)|placeholder|n/a|بيانات تجريبية|سجل تجريبي(?: للاختبار)?|وصف تجريبي|موطن تجريبي|تعليمات عناية تجريبية)[.!]?$',
  caseSensitive: false,
);

String? _content(Object? value) {
  final text = _text(value);
  if (text == null ||
      _placeholder.hasMatch(text.replaceAll(RegExp(r'\s+'), ' '))) {
    return null;
  }
  return text;
}

// Site-relative photos are served with the web app, not by the catalog API.
String? _imageUrl(Object? value) {
  final url = _text(value);
  return url == null ? null : Uri.base.resolve(url).toString();
}

Uri? _link(Object? value) {
  final uri = Uri.tryParse(_text(value) ?? '');
  final web = uri != null && (uri.isScheme('https') || uri.isScheme('http'));
  return web ? uri : null;
}

class Plant {
  const Plant(
    this.scientificName,
    this.commonName, {
    required this.id,
    this.englishName,
    this.imageUrl,
    this.status = ReviewStatus.demo,
    this.habitats = const [],
  });
  final String id, scientificName;
  final String? commonName, englishName, imageUrl;
  final ReviewStatus status;
  final List<String> habitats;

  factory Plant.fromJson(Json row) {
    final id = _text(row['id']);
    final name = _text(row['scientific_name']);
    if (id == null || name == null) {
      throw const FormatException('Invalid plant');
    }
    return Plant(
      name,
      _text(row['common_name']),
      id: id,
      englishName: _text(row['english_name']),
      imageUrl: _imageUrl(row['image_url']),
      status:
          ReviewStatus.values.asNameMap()[row['review_status']] ??
          ReviewStatus.demo,
      habitats: [...?(row['habitats'] as List?)],
    );
  }
}

class PlantDetails {
  PlantDetails.fromJson(Json row)
    : plant = Plant.fromJson(row),
      family = _content(row['family']),
      description = _content(row['description']),
      habitat = _content(row['native_habitat']),
      care = _content(row['care_instructions']),
      toxicity = _content(row['toxicity_information']),
      uses = _content(row['uses']),
      reviewer = _text(row['reviewed_by']),
      reviewedOn = DateTime.tryParse(_text(row['reviewed_on']) ?? ''),
      sources = [
        for (final source in (row['sources'] as List? ?? const []))
          if ((_text(source['title']), _link(source['url'])) case (
            final String title,
            final Uri url,
          ))
            (fact: source['fact'] as String, title: title, url: url),
      ],
      seasons = [
        for (final season in (row['seasons'] as List? ?? const []))
          (
            kind: season['kind'] as String,
            place: season['place'] as String,
            months: [...season['months'] as List],
          ),
      ],
      regions = [
        for (final region in (row['distributions'] as List? ?? const []))
          if (_content(region['region_name']) case final String name) name,
      ],
      images = [
        for (final image in (row['images'] as List? ?? const []))
          if (_imageUrl(image['image_url']) case final String url)
            (
              url: url,
              credit: _text(image['attribution']),
              photographer: _text(image['photographer']),
              license: _text(image['license']),
              source: _link(image['source_url']),
            ),
      ];
  final Plant plant;
  final String? family, description, habitat, care, toxicity, uses, reviewer;
  final DateTime? reviewedOn;
  final List<Source> sources;
  final List<Season> seasons;
  final List<String> regions;
  final List<Photo> images;
}

class PlantNotFound implements Exception {}

class Catalog {
  Catalog(this.client);
  final http.Client client;
  static const base = apiBaseUrl;
  static const supported = {
    'leaf_color',
    'flower_color',
    'leaf_shape',
    'plant_type',
    'habitat',
  };

  Future<Json> _get(
    String path,
    String language, [
    Map<String, String> params = const {},
  ]) async {
    final uri = Uri.parse(
      '${base.replaceFirst(RegExp(r'/$'), '')}/plants/$path',
    ).replace(queryParameters: {'lang': language, ...params});
    final response = await client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode == 404 &&
        (path.endsWith('/traits') || !path.contains('/') && path.isNotEmpty)) {
      throw PlantNotFound();
    }
    if (response.statusCode != 200) {
      throw http.ClientException('Catalog unavailable', uri);
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! Json || body['language'] != language) {
      throw const FormatException('Invalid catalog response');
    }
    return body;
  }

  Future<PlantList> _plants(
    String path,
    String language,
    Map<String, String> params,
  ) async {
    final body = await _get(path, language, params);
    if (body case {
      'count': int count,
      'plants': List rows,
    } when count == rows.length) {
      return (
        count: count,
        plants: rows.cast<Json>().map(Plant.fromJson).toList(),
      );
    }
    throw const FormatException('Invalid plant list');
  }

  Future<PlantList> explore(String language, [String search = '']) => _plants(
    '',
    language,
    {if (search.trim().isNotEmpty) 'search': search.trim()},
  );

  Future<List<Plant>> plants(String language) async =>
      (await explore(language)).plants;

  Future<PlantList> searchTraits(
    String language,
    Map<String, String> filters,
  ) => _plants('search/by-traits', language, {
    for (final e in filters.entries)
      if (supported.contains(e.key) && e.value.trim().isNotEmpty)
        e.key: e.value,
  });

  Future<List<TraitOption>> options(String language) async {
    final data = await _get('traits/options', language);
    return [
      for (final row in data['traits'] as List)
        if (supported.contains(row['trait_name']) &&
            (row['values'] as List).isNotEmpty)
          (
            code: row['trait_name'] as String,
            label: row['trait_label'] as String,
            values: {
              for (final v in row['values'])
                v['value_code'] as String: v['value_label'] as String,
            },
          ),
    ];
  }

  Future<PlantDetails> details(String language, String id) async {
    final data = await _get(Uri.encodeComponent(id), language);
    return PlantDetails.fromJson(data['plant'] as Json);
  }

  Future<List<Trait>> traits(String language, String id) async {
    final data = await _get('${Uri.encodeComponent(id)}/traits', language);
    final values = <String, List<String>>{};
    for (final row in data['traits'] as List) {
      if ((_content(row['trait_label']), _content(row['value_label'])) case (
        final String label,
        final String value,
      )) {
        values.putIfAbsent(label, () => []).add(value);
      }
    }
    final comma = language == 'ar' ? '، ' : ', ';
    return [
      for (final MapEntry(key: label, value: names) in values.entries)
        (label: label, value: names.join(comma)),
    ];
  }
}
