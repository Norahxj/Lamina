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
PENDING = "00000000-0000-0000-0000-000000000003"
ORIGIN = "http://localhost:5173"

# Read-only fixtures shared by the SELECT statements. No schema or records needed.
ROWS = f"""
WITH plants(id, scientific_name, family, common_name, description, native_habitat,
            toxicity_information, care_instructions, review_status, reviewed_by,
            reviewed_on) AS (VALUES
    ('{SIDR}', 'Ziziphus spina-christi', 'Rhamnaceae', 'Base', 'Fallback', NULL, NULL, NULL,
     'approved', 'Herbarium', '2026-12-01'),
    ('{OTHER}', 'Calotropis procera', NULL, 'Apple', NULL, NULL, NULL, NULL,
     'demo', NULL, NULL),
    ('{PENDING}', 'Lavandula dentata', NULL, 'Lavender', NULL, NULL, NULL, NULL,
     'pending', NULL, NULL)),
plant_translations(plant_id, language_code, common_name, description, native_habitat,
                   toxicity_information, care_instructions, uses) AS (VALUES
    ('{SIDR}', 'ar', 'سدر', NULL, NULL, NULL, NULL, 'عسل'),
    ('{SIDR}', 'en', 'Sidr', 'English', NULL, NULL, NULL, 'Honey')),
plant_seasons(id, plant_id, kind, place_ar, place_en, months) AS (VALUES
    (1, '{SIDR}', 'planting', 'المملكة', 'Saudi Arabia', '3,4')),
plant_traits(id, trait_name) AS (VALUES (1, 'leaf_color'), (2, 'plant_type')),
plant_trait_values(plant_id, trait_id, trait_value) AS (VALUES
    ('{SIDR}', 1, 'green'), ('{OTHER}', 1, 'green'), ('{PENDING}', 1, 'gray'),
    ('{SIDR}', 2, 'tree'), ('{OTHER}', 2, 'shrub')),
plant_trait_translations(trait_id, language_code, display_name) AS (VALUES
    (1, 'ar', 'لون الورقة'), (1, 'en', 'Leaf color')),
plant_trait_value_translations(trait_id, value_code, language_code, display_name) AS (
    VALUES (1, 'green', 'ar', 'أخضر'), (1, 'green', 'en', 'Green')),
plant_sources(plant_id, fact, title, url) AS (VALUES
    ('{SIDR}', 'family', 'Flora', 'https://example.org/flora')),
plant_images(id, plant_id, image_url, image_type, attribution, photographer, license,
             source_url) AS (
    VALUES ('{OTHER}', '{SIDR}', '/leaf.jpg', 'leaf', 'Full credit', 'Photographer',
            'CC BY 4.0', 'https://example.org/photo')),
regions(id, name_ar, name_en) AS (VALUES (1, 'الرياض', 'Riyadh')),
plant_distributions(plant_id, region_id, occurrence_status, source, last_verified) AS (
    VALUES ('{SIDR}', 1, 'present', 'Survey', '2026-01-01'))
"""


@pytest.fixture(scope="module")
def client():
    engine = create_engine("sqlite://", poolclass=StaticPool,
                           connect_args={"check_same_thread": False})

    @event.listens_for(engine, "connect")
    def add_postgres_functions(connection, record):
        connection.create_function("normalize_name", 1, lambda name: name and name.lower())
        connection.create_function(
            "strpos", 2, lambda name, term: name and term and name.find(term) + 1)

    @event.listens_for(engine, "before_cursor_execute", retval=True)
    def fixture_query(conn, cursor, statement, parameters, context, executemany):
        # SQLite stores UUIDs as text.
        sql = statement.replace("CAST(? AS UUID)", "?")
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
    ("plants p WHERE", "plants p WHERE 0 AND", 503),
    ("plant_sources", "missing_sources", 503),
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


@pytest.mark.parametrize("query,lang,name,region,description,uses,place", [
    ("", "ar", "سدر", "الرياض", "Fallback", "عسل", "المملكة"),
    ("?lang=en", "en", "Sidr", "Riyadh", "English", "Honey", "Saudi Arabia"),
])
def test_details(client, query, lang, name, region, description, uses, place):
    data = client.get(f"/plants/{SIDR}{query}").json()
    assert data["language"] == lang
    plant = data["plant"]
    assert plant["id"] == SIDR
    assert plant["common_name"] == name
    assert plant["description"] == description
    assert plant["uses"] == uses
    assert plant["seasons"] == [{"kind": "planting", "place": place, "months": "3,4"}]
    assert plant["review_status"] == "approved"
    assert (plant["reviewed_by"], plant["reviewed_on"]) == ("Herbarium", "2026-12-01")
    assert plant["sources"] == [
        {"fact": "family", "title": "Flora", "url": "https://example.org/flora"}]
    assert plant["images"] == [{
        "id": OTHER, "image_url": "/leaf.jpg", "image_type": "leaf",
        "attribution": "Full credit", "photographer": "Photographer",
        "license": "CC BY 4.0", "source_url": "https://example.org/photo",
    }]
    assert plant["distributions"] == [{
        "region_id": 1, "region_name": region, "occurrence_status": "present",
        "source": "Survey", "last_verified": "2026-01-01",
    }]


@pytest.mark.parametrize("path", ["/plants/", "/plants/search/by-traits"])
def test_list_images(client, path):
    plants = client.get(path).json()["plants"]
    assert {plant["id"]: plant["image_url"] for plant in plants} == {
        SIDR: "/leaf.jpg", OTHER: None,
    }


@pytest.mark.parametrize("path", ["/plants/", "/plants/search/by-traits"])
def test_list_shows_both_names(client, path):
    plants = client.get(path, params={"lang": "ar"}).json()["plants"]
    assert {plant["common_name"]: plant["english_name"] for plant in plants} == {
        "سدر": "Base", "Apple": "Apple",
    }


def test_no_related_rows(client):
    plant = client.get(f"/plants/{OTHER}").json()["plant"]
    assert plant["images"] == plant["distributions"] == plant["sources"] == plant["seasons"] == []
    assert plant["review_status"] == "demo"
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


@pytest.mark.parametrize("path,params", [
    ("/plants/", {}),
    ("/plants/", {"search": "Lavandula"}),
    ("/plants/search/by-traits", {}),
    ("/plants/search/by-traits", {"leaf_color": "gray"}),
])
def test_pending_plant_is_not_listed(client, path, params):
    plants = client.get(path, params=params).json()["plants"]
    assert PENDING not in [plant["id"] for plant in plants]


@pytest.mark.parametrize("suffix", ["", "/traits"])
def test_pending_plant_is_not_found(client, suffix):
    assert client.get(f"/plants/{PENDING}{suffix}").status_code == 404


@pytest.mark.parametrize("path", ["invalid", "traits/options?lang=fr", SIDR + "?lang=fr"])
def test_validation(client, path):
    assert client.get("/plants/" + path).status_code == 422


@pytest.mark.parametrize("term", ["ZIZI", "سدر", "sidr"])
def test_name_search(client, term):
    result = client.get("/plants/", params={"search": term}).json()
    assert result["count"] == 1
    assert result["plants"][0]["common_name"] == "سدر"


def test_development_docs(client):
    for path in ("/docs", "/redoc", "/openapi.json"):
        assert client.get(path).status_code == 200


@pytest.mark.parametrize("field,limit", [
    ("search", 255), ("leaf_color", 150), ("flower_color", 150),
    ("leaf_shape", 150), ("plant_type", 150),
])
def test_text_limits(client, field, limit):
    path = "/plants/" if field == "search" else "/plants/search/by-traits"
    value = "س" * limit
    response = client.get(path, params={field: value})
    assert response.status_code == 200
    assert response.json()["count"] == 0
    with patch.object(sys.modules["app.database"].engine, "connect") as connect:
        for invalid in (value + "س", "", "   ", "abc\x00def", "a\nb"):
            response = client.get(path, params={field: invalid})
            assert response.status_code == 422
            error = response.json()["detail"][0]
            assert error["loc"] == ["query", field]
            assert "input" not in error and "ctx" not in error
            assert value not in response.text
        connect.assert_not_called()


@pytest.mark.parametrize("query,status", [
    ("search=a&search=b", 400),
    ("lang=en&lang=ar", 400),
    ("search=%GG", 400),
    ("search=%FF", 422),
    ("search=" + "x" * 8192, 414),
    ("&".join(f"key{i}=x" for i in range(17)), 400),
])
def test_bad_query_rejected_before_database(client, query, status):
    with patch.object(sys.modules["app.database"].engine, "connect") as connect:
        response = client.get("/plants/?" + query, headers={"Origin": ORIGIN})
        connect.assert_not_called()
    assert response.status_code == status
    assert response.headers["access-control-allow-origin"] == ORIGIN
    assert len(response.content) < 300


def test_safe_local_diagnostics(client, caplog):
    failure = OperationalError("SELECT private_sql", None, Exception("private failure"))
    with patch.object(sys.modules["app.database"].engine, "connect", side_effect=failure):
        response = client.get("/plants/?search=private_term")
    assert response.status_code == 503
    assert response.json() == {"detail": "Catalog unavailable"}
    assert "OperationalError" in caplog.text
    assert "private" not in caplog.text


def test_query_values_remain_bound(client):
    engine = sys.modules["app.database"].engine
    captured = []

    def capture(conn, cursor, statement, parameters, context, executemany):
        captured.append((statement, parameters))

    event.listen(engine, "before_cursor_execute", capture)
    try:
        value = "O'Brien"
        assert client.get("/plants/", params={"search": value}).status_code == 200
        response = client.get("/plants/search/by-traits", params={"plant_type": value})
        assert response.json()["filters"] == {"plant_type": value}
    finally:
        event.remove(engine, "before_cursor_execute", capture)
    searches = [(sql, parameters) for sql, parameters in captured if parameters]
    assert len(searches) == 2
    for statement, parameters in searches:
        assert value not in statement
        assert any(value in param for param in parameters)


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
    headers["Access-Control-Request-Method"] = "POST"
    assert client.options("/plants/identify", headers=headers).status_code == 200
    headers["Access-Control-Request-Method"] = "DELETE"
    assert client.options("/plants/", headers=headers).status_code == 400
    assert client.post("/plants/").status_code == 405
