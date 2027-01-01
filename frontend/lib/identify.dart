import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'catalog.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'land_page.dart';
import 'lands.dart';
import 'theme.dart';

typedef SimilarPhoto = ({String url, String credit});

typedef Candidate = ({
  String scientificName,
  String? commonName,
  String? englishName,
  double score,
  Plant? plant,
  List<SimilarPhoto> photos,
});

typedef Identifier =
    Future<List<Candidate>> Function(Uint8List photo, String language);

class IdentificationLimitReached implements Exception {}

String? photoType(Uint8List bytes) {
  bool startsWith(List<int> signature) =>
      bytes.length >= signature.length &&
      signature.indexed.every((e) => bytes[e.$1] == e.$2);
  if (startsWith([0xff, 0xd8, 0xff])) return 'image/jpeg';
  if (startsWith([0x89, 0x50, 0x4e, 0x47])) return 'image/png';
  return null;
}

Future<bool> isUsablePhoto(Uint8List bytes) async {
  if (photoType(bytes) == null) return false;
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    (await codec.getNextFrame()).image.dispose();
    codec.dispose();
    return true;
  } catch (_) {
    return false;
  }
}

Future<List<Candidate>> requestCandidates(
  http.Client client,
  Uint8List photo,
  String language,
) async {
  final base = Catalog.base.replaceFirst(RegExp(r'/$'), '');
  final uri = Uri.parse(
    '$base/plants/identify',
  ).replace(queryParameters: {'lang': language});
  final response = await client
      .post(uri, headers: {'Content-Type': photoType(photo)!}, body: photo)
      .timeout(const Duration(seconds: 25));
  if (response.statusCode == 429) throw IdentificationLimitReached();
  if (response.statusCode != 200) {
    throw http.ClientException('Identification unavailable', uri);
  }
  final body = jsonDecode(utf8.decode(response.bodyBytes)) as Json;
  return [
    for (final row in (body['candidates'] as List).cast<Json>())
      _candidate(row),
  ];
}

Candidate _candidate(Json row) {
  final scientificName = row['scientific_name'] as String;
  final commonName = row['common_name'] as String?;
  final plantId = row['plant_id'] as String?;
  return (
    scientificName: scientificName,
    commonName: commonName,
    englishName: row['english_name'] as String?,
    score: (row['score'] as num).toDouble(),
    plant: plantId == null
        ? null
        : Plant(scientificName, commonName, id: plantId),
    photos: [
      for (final image in row['images'] as List? ?? const [])
        (url: image['url'] as String, credit: image['credit'] as String),
    ],
  );
}

class IdentifyPage extends StatefulWidget {
  const IdentifyPage({
    super.key,
    required this.toggle,
    required this.open,
    required this.identifier,
  });
  final VoidCallback toggle;
  final ValueChanged<Plant> open;
  final Identifier identifier;

  @override
  State<IdentifyPage> createState() => _IdentifyPageState();
}

class _IdentifyPageState extends State<IdentifyPage> {
  Uint8List? photo;
  Future<List<Candidate>>? request;
  bool picking = false;
  bool invalid = false;

  Future<void> pick(ImageSource source) async {
    if (picking) return;
    setState(() => picking = true);
    Uint8List? bytes;
    var failed = false;
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 88,
      );
      bytes = await file?.readAsBytes();
      failed = bytes != null && !await isUsablePhoto(bytes);
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      picking = false;
      final cancelled = bytes == null && !failed;
      if (cancelled) return;
      invalid = failed;
      photo = failed ? null : bytes;
      request = null;
    });
  }

  void identify() => setState(() {
    if (picking) return;
    final language = Strings.of(context).localeName;
    request = widget.identifier(photo!, language)..ignore();
  });

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final photo = this.photo;
    final request = this.request;
    final pickers = _PhotoButtons(pick: pick, again: photo != null);
    return Scaffold(
      body: LandPage(
        land: landOf('plains'),
        toggle: widget.toggle,
        share: request == null ? 0.6 : 0.42,
        maxWidth: Space.maxWidth,
        photo: photo == null
            ? null
            : Image.memory(
                photo,
                fit: BoxFit.cover,
                semanticLabel: s.yourPhoto,
              ),
        title: photo == null ? s.identify : null,
        note: photo == null ? Text(s.photoPrompt) : null,
        action: switch ((photo, request)) {
          (null, _) => pickers,
          (_, null) => FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 56),
            ),
            onPressed: identify,
            icon: const Icon(Icons.search),
            label: Text(s.identifyAction),
          ),
          _ => null,
        },
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.xl,
          children: [
            if (invalid)
              CatalogStatus(
                s.photoInvalid,
                icon: Icons.image_not_supported_outlined,
              ),
            if (photo != null) pickers,
            if (request == null) ...[
              Text(s.photoPrivacy),
              const _Tips(),
            ] else
              _Results(request, open: widget.open, retry: identify),
          ],
        ),
      ),
    );
  }
}

class _PhotoButtons extends StatelessWidget {
  const _PhotoButtons({required this.pick, required this.again});
  final ValueChanged<ImageSource> pick;
  final bool again;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    const size = Size(48, 56);
    return CardRows(
      [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: size,
            backgroundColor: again ? Palette.sage : Palette.green,
            foregroundColor: again ? Palette.ink : Palette.white,
          ),
          onPressed: () => pick(ImageSource.camera),
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(again ? s.retakePhoto : s.takePhoto),
        ),
        _PhotoMenuAnchor(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: size,
              backgroundColor: again ? Palette.sage : Palette.white,
              foregroundColor: Palette.ink,
            ),
            onPressed: () => pick(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(s.choosePhoto),
          ),
        ),
      ],
      columns: MediaQuery.textScalerOf(context).scale(16) > 22 ? 1 : 2,
      gap: Space.sm,
    );
  }
}

class _PhotoMenuAnchor extends StatelessWidget {
  const _PhotoMenuAnchor({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      if (kIsWeb)
        Positioned.fill(
          child: HtmlElementView.fromTagName(tagName: 'div', isVisible: false),
        ),
      child,
    ],
  );
}

class _Tips extends StatelessWidget {
  const _Tips();

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.md,
      children: [
        PageHeading(s.photoTips),
        for (final (icon, tip) in [
          (Icons.center_focus_strong_outlined, s.tipOnePlant),
          (Icons.eco_outlined, s.tipParts),
          (Icons.wb_sunny_outlined, s.tipLight),
        ])
          Row(
            spacing: Space.md,
            children: [
              Icon(icon, color: Palette.green),
              Expanded(
                child: Text(tip, style: Theme.of(context).textTheme.bodyLarge),
              ),
            ],
          ),
      ],
    );
  }
}

class _Results extends StatelessWidget {
  const _Results(this.request, {required this.open, required this.retry});
  final Future<List<Candidate>> request;
  final ValueChanged<Plant> open;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return FutureBuilder<List<Candidate>>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return CatalogStatus(s.identifying, loading: true);
        }
        if (snapshot.hasError) {
          return CatalogStatus(
            snapshot.error is IdentificationLimitReached
                ? s.identifyLimit
                : s.identifyError,
            icon: Icons.cloud_off_outlined,
            action: retry,
          );
        }
        final candidates = snapshot.requireData;
        if (candidates.isEmpty) {
          return CatalogStatus(s.noCandidates, icon: Icons.search_off);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.md,
          children: [
            PageHeading(s.candidates),
            Text(s.candidatesNote),
            Text(s.poweredBy, style: Theme.of(context).textTheme.bodySmall),
            for (final candidate in candidates)
              _CandidateCard(candidate, open: open),
          ],
        );
      },
    );
  }
}

class _CandidateCard extends StatelessWidget {
  const _CandidateCard(this.candidate, {required this.open});
  final Candidate candidate;
  final ValueChanged<Plant> open;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    final plant = candidate.plant;
    return Panel(
      onTap: plant == null ? null : () => open(plant),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.sm,
        children: [
          if (candidate.commonName case final String name)
            Text(name, style: t.titleLarge),
          if (candidate.englishName case final String english
              when english != candidate.commonName)
            LatinText(english),
          Text(
            candidate.scientificName,
            textDirection: TextDirection.ltr,
            textAlign: Directionality.of(context) == TextDirection.rtl
                ? TextAlign.right
                : TextAlign.left,
            style: t.bodyLarge!.copyWith(
              fontFamily: 'Inter',
              fontStyle: FontStyle.italic,
            ),
          ),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: candidate.score,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: Palette.sage,
            ),
          ),
          Text(
            s.confidence((candidate.score * 100).round()),
            style: t.bodyMedium,
          ),
          if (candidate.photos.isNotEmpty) _SimilarPhotos(candidate.photos),
          Text(
            plant == null ? s.notInCatalog : s.viewDetails,
            style: t.bodyMedium!.copyWith(
              color: plant == null ? Palette.muted : Palette.green,
              fontWeight: plant == null ? null : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SimilarPhotos extends StatelessWidget {
  const _SimilarPhotos(this.photos);
  final List<SimilarPhoto> photos;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.xs,
      children: [
        Text(s.similarPhotos, style: t.titleMedium),
        CardRows(
          [
            for (final photo in photos)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.xs,
                children: [
                  _SimilarPhotoFrame(photo.url),
                  LatinText(photo.credit, style: t.bodySmall),
                ],
              ),
          ],
          columns: 3,
          gap: Space.sm,
        ),
      ],
    );
  }
}

class _SimilarPhotoFrame extends StatelessWidget {
  const _SimilarPhotoFrame(this.url);
  final String url;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(Space.sm),
      child: ColoredBox(
        color: Palette.sage,
        child: Image.network(
          url,
          fit: BoxFit.contain,
          semanticLabel: Strings.of(context).similarPhotos,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          errorBuilder: (_, _, _) =>
              const Icon(Icons.broken_image_outlined, color: Palette.green),
        ),
      ),
    ),
  );
}
