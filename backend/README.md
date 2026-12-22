# Lamina catalog API

Run commands from `backend` with the backend virtual environment activated.
Install dependencies with `python -m pip install -r requirements.txt`.

## Local Flutter Web development

With the existing PostgreSQL connection configured, start the API in PowerShell.

```powershell
$env:LAMINA_CORS_ORIGINS = "http://localhost:5173,http://127.0.0.1:5173"
python -m uvicorn app.main:app --reload
```

Run Flutter Web with `flutter run -d chrome --web-port 5173` from the Flutter
project. Use `http://127.0.0.1:8000` as the API base URL. Interactive API
documentation is available at `/docs`.

CORS is disabled by default. Set only the exact frontend origins needed for
each deployment, including scheme and port, without paths or trailing slashes.
The API accepts cross-origin GET requests and rejects wildcard configuration.

## Catalog

All catalog routes accept `lang=ar` (default) or `lang=en`. Missing plant
translations fall back to the base plant fields. Invalid UUIDs or languages
return HTTP 422. Unknown plant IDs return HTTP 404.

| GET path | Response |
| --- | --- |
| `/plants/?search=Sidr` | Plant list with optional scientific or common name search across languages |
| `/plants/traits/options` | Language, trait count and grouped distinct values currently assigned to plants |
| `/plants/search/by-traits?leaf_color=green&plant_type=tree` | Plants matching all supplied filters |
| `/plants/{plant_id}` | Language and a single `plant` with catalog fields, images and distributions |
| `/plants/{plant_id}/traits` | Localized traits assigned to one plant |

For example, a group in the `traits` array from `/plants/traits/options?lang=en`
looks like this.

```json
{
  "trait_name": "leaf_color",
  "trait_label": "Leaf color",
  "values": [{"value_code": "green", "value_label": "Green"}]
}
```

Display labels fall back to codes. Send codes as filter values. Search supports
`leaf_color`, `flower_color`, `leaf_shape` and `plant_type`.

Each entry in `plant.images` contains `id`, `image_url`, `image_type` and
`attribution`. Each entry in `plant.distributions` contains `region_id`,
localized `region_name`, `occurrence_status`, `source` and `last_verified`.
Both arrays are empty when no corresponding rows exist.

## Tests

Run `python -m pytest -q`. Tests use FastAPI's test client and synthetic rows
in memory. They replace the database module before importing the app and
adapt PostgreSQL UUID casts and `ILIKE` for SQLite. They do not validate a
live PostgreSQL deployment.
