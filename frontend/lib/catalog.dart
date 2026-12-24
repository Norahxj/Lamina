import 'dart:convert';
import 'package:http/http.dart' as http;

class Plant {
  const Plant(this.scientificName, this.commonName);
  final String scientificName;
  final String? commonName;
}

class Catalog {
  Catalog(this.client);
  final http.Client client;
  static const base = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8001',
  );

  Future<List<Plant>> preview(String language) async {
    final uri = Uri.parse(
      '${base.replaceFirst(RegExp(r'/$'), '')}/plants/',
    ).replace(queryParameters: {'lang': language});
    final response = await client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw http.ClientException('Catalog unavailable', uri);
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body case {
      'language': String locale,
      'count': int count,
      'plants': List rows,
    } when locale == language && count == rows.length) {
      return [
        for (final row in rows.take(2))
          if (row case {
            'scientific_name': String name,
          } when name.trim().isNotEmpty)
            Plant(name, row['common_name'] as String?),
      ];
    }
    throw const FormatException('Invalid catalog response');
  }
}
