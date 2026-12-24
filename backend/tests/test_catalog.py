"""Exercise the API with synthetic rows and no import of the real database module."""

import sys
from types import ModuleType
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, event
from sqlalchemy.exc import OperationalError
from sqlalchemy.pool import StaticPool

from app.config import settings_from_env


SIDR = "00000000-0000-0000-0000-000000000001"
OTHER = "00000000-0000-0000-0000-000000000002"
ORIGIN = "http://localhost:5173"

# Read-only fixtures shared by the SELECT statements. No schema or records needed.
ROWS = f"""
WITH plants(id, scientific_name, family, common_name, description, native_habitat,
            toxicity_information, care_instructions) AS (VALUES
    ('{SIDR}', 'Ziziphus spina-christi', 'Rhamnaceae', 'Base', 'Fallback', NULL, NULL, NULL),
    ('{OTHER}', 'Calotropis procera', NULL, 'Apple', NULL, NULL, NULL, NULL)),
plant_translations(plant_id, language_code, common_name, description, native_habitat,
                   toxicity_information, care_instructions) AS (VALUES
    ('{SIDR}', 'ar', 'سدر', NULL, NULL, NULL, NULL),
    ('{SIDR}', 'en', 'Sidr', 'English', NULL, NULL, NULL)),
plant_traits(id, trait_name) AS (VALUES (1, 'leaf_color'), (2, 'plant_type')),
plant_trait_values(plant_id, trait_id, trait_value) AS (VALUES
    ('{SIDR}', 1, 'green'), ('{OTHER}', 1, 'green'),
    ('{SIDR}', 2, 'tree'), ('{OTHER}', 2, 'shrub')),
plant_trait_translations(trait_id, language_code, display_name) AS (VALUES
    (1, 'ar', 'لون الورقة'), (1, 'en', 'Leaf color')),
plant_trait_value_translations(trait_id, value_code, language_code, display_name) AS (
    VALUES (1, 'green', 'ar', 'أخضر'), (1, 'green', 'en', 'Green')),
plant_images(id, plant_id, image_url, image_type, attribution) AS (
    VALUES ('{OTHER}', '{SIDR}', '/leaf.jpg', 'leaf', 'Photographer')),
regions(id, name_ar, name_en) AS (VALUES (1, 'الرياض', 'Riyadh')),
plant_distributions(plant_id, region_id, occurrence_status, source, last_verified) AS (
    VALUES ('{SIDR}', 1, 'present', 'Survey', '2026-01-01'))
"""


@pytest.fixture(scope="module")
def client():
    engine = create_engine("sqlite://", poolclass=StaticPool,
                           connect_args={"check_same_thread": False})

    @event.listens_for(engine, "before_cursor_execute", retval=True)
    def fixture_query(conn, cursor, statement, parameters, context, executemany):
        # SQLite stores UUIDs as text and LIKE ignores ASCII case by default.
        sql = statement.replace("CAST(? AS UUID)", "?").replace("ILIKE", "LIKE")
        return ROWS + sql, parameters

    database = ModuleType("app.database")
    database.engine = engine
    with patch.dict(sys.modules, {"app.database": database}):
        database.settings = settings_from_env({
            "LAMINA_CORS_ORIGINS": ORIGIN + ", http://127.0.0.1:5173",
        })
        from app.main import app

        with TestClient(app) as session:
            yield session
    engine.dispose()


def test_ready(client):
    response = client.get("/ready")
    assert response.status_code == 200
    assert response.json() == {"status": "ready"}


@pytest.mark.parametrize("failure", [
    OperationalError(None, None, Exception("private diagnostics")),
    TimeoutError("private diagnostics"),
])
def test_health_independent_of_database(client, failure):
    engine = sys.modules["app.database"].engine
    with patch.object(engine, "connect", side_effect=failure) as connect:
        assert client.get("/health").json() == {"status": "healthy"}
        connect.assert_not_called()
        response = client.get("/ready")
    assert response.status_code == 503
    assert response.json() == {"status": "unavailable"}


@pytest.mark.parametrize("table, replacement, status", [
    ("plants", "plants WHERE 0", 503),
    ("plant_images", "missing_images", 503),
    ("plant_images", "plant_images WHERE 0", 200),
])
def test_ready_catalog_requirements(client, table, replacement, status):
    engine = sys.modules["app.database"].engine

    def adjust_fixture(conn, cursor, statement, parameters, context, executemany):
        return statement.replace(f"FROM {table}", f"FROM {replacement}"), parameters

    event.listen(engine, "before_cursor_execute", adjust_fixture, retval=True)
    try:
        response = client.get("/ready")
    finally:
        event.remove(engine, "before_cursor_execute", adjust_fixture)
    assert response.status_code == status
    assert response.json() == {"status": "ready" if status == 200 else "unavailable"}


@pytest.mark.parametrize("query,lang,name,region,description", [
    ("", "ar", "سدر", "الرياض", "Fallback"),
    ("?lang=en", "en", "Sidr", "Riyadh", "English"),
])
def test_details(client, query, lang, name, region, description):
    data = client.get(f"/plants/{SIDR}{query}").json()
    assert data["language"] == lang
    plant = data["plant"]
    assert plant["id"] == SIDR
    assert plant["common_name"] == name
    assert plant["description"] == description
    assert plant["images"] == [{"id": OTHER, "image_url": "/leaf.jpg",
                                "image_type": "leaf", "attribution": "Photographer"}]
    assert plant["distributions"] == [{
        "region_id": 1, "region_name": region, "occurrence_status": "present",
        "source": "Survey", "last_verified": "2026-01-01",
    }]


def test_no_related_rows(client):
    plant = client.get(f"/plants/{OTHER}").json()["plant"]
    assert plant["images"] == plant["distributions"] == []
    assert plant["common_name"] == "Apple"


@pytest.mark.parametrize("lang,label,value", [
    ("ar", "لون الورقة", "أخضر"), ("en", "Leaf color", "Green"),
])
def test_options(client, lang, label, value):
    data = client.get("/plants/traits/options", params={"lang": lang}).json()
    assert data["language"] == lang
    assert data["count"] == 2
    color, kind = data["traits"]
    assert color == {"trait_name": "leaf_color", "trait_label": label,
                     "values": [{"value_code": "green", "value_label": value}]}
    assert kind["trait_label"] == "plant_type"
    assert [v["value_label"] for v in kind["values"]] == ["shrub", "tree"]
    traits = client.get(f"/plants/{SIDR}/traits?lang={lang}").json()["traits"]
    assert traits[0]["value_label"] == value


@pytest.mark.parametrize("suffix", ["", "/traits"])
def test_missing(client, suffix):
    response = client.get("/plants/00000000-0000-0000-0000-000000000099" + suffix)
    assert response.status_code == 404
    assert response.json() == {"detail": "Plant not found"}


@pytest.mark.parametrize("path", ["invalid", "traits/options?lang=fr", SIDR + "?lang=fr"])
def test_validation(client, path):
    assert client.get("/plants/" + path).status_code == 422


@pytest.mark.parametrize("term", ["ZIZI", "سدر", "sidr"])
def test_name_search(client, term):
    result = client.get("/plants/", params={"search": term}).json()
    assert result["count"] == 1
    assert result["plants"][0]["common_name"] == "سدر"


def test_combined_filters(client):
    filters = {"leaf_color": "green", "plant_type": "tree"}
    path = "/plants/search/by-traits"
    result = client.get(path, params=filters).json()
    assert result["filters"] == filters
    assert [plant["id"] for plant in result["plants"]] == [SIDR]
    filters["leaf_color"] = "red"
    assert client.get(path, params=filters).json()["count"] == 0


def test_cors(client):
    headers = {"Origin": ORIGIN, "Access-Control-Request-Method": "GET"}
    response = client.options("/plants/", headers=headers)
    assert response.headers["access-control-allow-origin"] == ORIGIN
    response = client.get("/plants/", headers={"Origin": "https://example.org"})
    assert "access-control-allow-origin" not in response.headers
