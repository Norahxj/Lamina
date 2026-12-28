# Lamina

# 🌿 Lamina

**Lamina** is a plant identification application designed to help users discover and learn about the plants around them.

The name *Lamina* comes from the botanical term for the flat, expanded part of a leaf, commonly known as the **leaf blade**. This part plays an important role in plant identification, as its shape, structure, and other visible characteristics provide valuable clues for recognizing and classifying plant species.

## 🌱 About the Project

Lamina aims to make plant identification simple, accessible, and educational, encouraging users to explore and better understand the natural world.

🚧 **Project Status:** Under Development

## Run it locally

Docker starts PostgreSQL, applies the schema, loads the three sample plants and serves the API at `http://127.0.0.1:8001`.

```bash
docker compose up --build
```

Then start the web app from `frontend/`. This needs Flutter 3.44.4.

```bash
flutter pub get
flutter run -d chrome --web-hostname localhost --web-port 5173
```

`docker compose down` stops the services. Add `--volumes` to delete the local database as well.

## Project structure

| Folder | Contents |
| --- | --- |
| [frontend](frontend/README.md) | Flutter web app in Arabic and English |
| [backend](backend/README.md) | FastAPI catalog service |
| [database](database/README.md) | PostgreSQL schema, migrations and sample data |
| [worker](worker/README.md) | Cloudflare Worker in front of the beta |
| [docs](docs) | Requirements, design, diagrams and decision records |

GitHub runs the tests of every part, a secret scan and dependency checks on each pull request. The steps are in [checks.yml](.github/workflows/checks.yml).
