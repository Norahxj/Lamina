import json
import os
import sys
from pathlib import Path
from unittest.mock import patch
from uuid import uuid4

import psycopg
import pytest
from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError, ProgrammingError

DATABASE = Path(__file__).resolve().parents[2] / "database"
ALEMBIC = Config(DATABASE / "alembic.ini")

pytestmark = pytest.mark.skipif(
    not os.environ.get("PGHOST"), reason="Set PGHOST to run the PostgreSQL tests"
)


@pytest.fixture
def database(monkeypatch):
    monkeypatch.syspath_prepend(DATABASE)
    name = f"lamina_test_{uuid4().hex[:12]}"
    with psycopg.connect(autocommit=True) as server:
        server.execute(f"CREATE DATABASE {name}")
        monkeypatch.setenv("PGDATABASE", name)
        yield name
        server.execute(f"DROP DATABASE {name} WITH (FORCE)")


@pytest.fixture
def client(database, monkeypatch):
    from postgres import postgres_engine
    from sample_data import load_sample_data

    command.upgrade(ALEMBIC, "head")
    with postgres_engine().begin() as connection:
        load_sample_data(connection)

    monkeypatch.setenv("LAMINA_ENV", "development")
    monkeypatch.setenv("DB_HOST", os.environ["PGHOST"])
    monkeypatch.setenv("DB_PORT", os.environ.get("PGPORT", "5432"))
    monkeypatch.setenv("DB_NAME", database)
    monkeypatch.setenv("DB_USER", os.environ["PGUSER"])
    monkeypatch.setenv("DB_PASSWORD", os.environ.get("PGPASSWORD", ""))
    with patch.dict(sys.modules):
        from app.main import app, engine

        with TestClient(app) as session:
            yield session
        engine.dispose()


def create_unversioned_catalog():
    from beta_plan import load_plan

    with psycopg.connect() as connection:
        for sql in load_plan().values():
            connection.execute(sql, prepare=False)


def plant_names():
    with psycopg.connect() as connection:
        rows = connection.execute("SELECT scientific_name FROM plants ORDER BY 1")
        return [name for (name,) in rows]


def test_catalog_queries(client):
    assert client.get("/ready").json() == {"status": "ready"}

    found = client.get("/plants/", params={"search": "السدر"}).json()
    assert [plant["scientific_name"] for plant in found["plants"]] == ["Ziziphus spina-christi"]
    assert client.get("/plants/", params={"search": "SIDR", "lang": "en"}).json()["count"] == 1

    trees = client.get("/plants/search/by-traits", params={"plant_type": "tree"}).json()
    assert trees["count"] == 2
    assert client.get("/plants/traits/options").json()["count"] == 4

    plant_id = found["plants"][0]["id"]
    assert client.get(f"/plants/{plant_id}").json()["plant"]["images"] == []
    assert client.get(f"/plants/{plant_id}/traits").json()["count"] == 4
    assert client.get(f"/plants/{uuid4()}").status_code == 404


@pytest.mark.parametrize("stored,search", [
    ("العُشر", "العشر"),
    ("العشر", "العُشْر"),
    ("الأراك", "الاراك"),
    ("الأراك", "الا\u0654راك"),
    ("الشورى", "الشوري"),
    ("السمرة", "السمره"),
    ("السدر", "الســدر"),
])
def test_arabic_search_ignores_spelling_variants(client, stored, search):
    with psycopg.connect() as connection:
        connection.execute(
            "UPDATE plant_translations SET common_name = %s FROM plants p "
            "WHERE p.id = plant_id AND language_code = 'ar' "
            "AND p.scientific_name = 'Calotropis procera'",
            (stored,),
        )
        connection.execute("DELETE FROM plants WHERE scientific_name LIKE 'Ziziphus%'")

    found = client.get("/plants/", params={"search": search}).json()

    assert [plant["common_name"] for plant in found["plants"]] == [stored]


@pytest.mark.parametrize("search", ["%", "_", "\u064f"])
def test_search_without_letters_finds_nothing(client, search):
    assert client.get("/plants/", params={"search": search}).json()["count"] == 0


def test_new_plant_stays_hidden_until_approved(client):
    with psycopg.connect(autocommit=True) as connection:
        plant_id, status = connection.execute(
            "INSERT INTO plants (scientific_name) VALUES ('Lavandula dentata') "
            "RETURNING id, review_status"
        ).fetchone()
        connection.execute(
            "INSERT INTO plant_sources (plant_id, fact, title, url) "
            "VALUES (%s, 'flower_color', 'Flora of KSA', 'https://example.org/lavandula')",
            (plant_id,),
        )
        assert status == "pending"
        assert client.get(f"/plants/{plant_id}").status_code == 404

        with pytest.raises(psycopg.errors.CheckViolation):
            connection.execute(
                "UPDATE plants SET review_status = 'approved' WHERE id = %s", (plant_id,)
            )

        connection.execute(
            "UPDATE plants SET review_status = 'approved', reviewed_by = 'Herbarium', "
            "reviewed_on = '2026-12-01' WHERE id = %s",
            (plant_id,),
        )

    plant = client.get(f"/plants/{plant_id}").json()["plant"]
    assert plant["review_status"] == "approved"
    assert plant["sources"] == [{
        "fact": "flower_color",
        "title": "Flora of KSA",
        "url": "https://example.org/lavandula",
    }]


@pytest.fixture
def sourced_client(client):
    load_plants(sourced_catalog())
    return client


def sourced_catalog():
    return json.loads((DATABASE / "catalog" / "plants.json").read_text(encoding="utf-8"))


def load_plants(catalog):
    from load_catalog import load_catalog
    from postgres import postgres_engine

    with postgres_engine().begin() as connection:
        return load_catalog(connection, catalog)


def test_sourced_plants_are_published_without_a_reviewer(sourced_client):
    plants = sourced_client.get("/plants/").json()["plants"]

    assert len(plants) == 43
    assert {plant["review_status"] for plant in plants} == {"sourced"}
    assert {plant["reviewed_by"] for plant in plants} == {None}


def test_every_published_fact_has_a_source_and_a_label(sourced_client):
    for listed in sourced_client.get("/plants/").json()["plants"]:
        path = f"/plants/{listed['id']}"
        plant = sourced_client.get(path).json()["plant"]
        traits = sourced_client.get(f"{path}/traits").json()["traits"]
        optional = ("common_name", "family", "description", "native_habitat",
                    "toxicity_information", "uses", "seasons")
        facts = {fact for fact in optional if plant[fact]} | {row["trait_name"] for row in traits}

        assert facts == {source["fact"] for source in plant["sources"]}
        assert all(row["value_label"] != row["value_code"] for row in traits)
        photo = Path(__file__).resolve().parents[2] / "frontend/web" / plant["image_url"][1:]
        assert photo.is_file()


def test_every_plant_belongs_to_a_habitat(sourced_client):
    plants = sourced_client.get("/plants/").json()["plants"]
    coasts = sourced_client.get("/plants/search/by-traits", params={"habitat": "coasts"}).json()

    assert all(plant["habitats"] for plant in plants)
    assert [plant["id"] for plant in coasts["plants"]] == [
        plant["id"] for plant in plants if "coasts" in plant["habitats"]
    ]


def test_each_season_names_one_of_the_season_sources():
    for plant in sourced_catalog()["plants"]:
        sources = {season["source"] for season in plant.get("seasons", [])}
        assert sources == set(plant["sources"].get("seasons", []))


def test_seasons_keep_their_place_and_months(sourced_client):
    found = sourced_client.get("/plants/", params={"search": "الأراك"}).json()["plants"]
    plant = sourced_client.get(f"/plants/{found[0]['id']}").json()["plant"]

    assert plant["seasons"] == [
        {"kind": "flowering", "place": "المملكة", "months": [2, 3, 4]},
        {"kind": "planting", "place": "المملكة", "months": [2, 3]},
    ]


def test_sourced_plants_replace_the_demo_values(sourced_client):
    found = sourced_client.get("/plants/", params={"search": "Ziziphus spina-christi"}).json()["plants"]
    traits = sourced_client.get(f"/plants/{found[0]['id']}/traits").json()["traits"]

    assert "leaf_color" not in {row["trait_name"] for row in traits}


def test_loading_again_keeps_an_approved_plant(sourced_client):
    with psycopg.connect() as connection:
        connection.execute(
            "UPDATE plants SET review_status = 'approved', reviewed_by = 'Herbarium', "
            "reviewed_on = '2026-12-01', family = 'Corrected' "
            "WHERE scientific_name = 'Lavandula dentata'"
        )

    assert len(load_plants(sourced_catalog())) == 42

    lavender = sourced_client.get("/plants/", params={"search": "Lavandula"}).json()["plants"][0]
    assert (lavender["review_status"], lavender["family"]) == ("approved", "Corrected")


@pytest.mark.parametrize("fact", ["family", "habitat", "seasons", "uses"])
def test_plant_with_an_unsourced_fact_is_refused(client, fact):
    catalog = sourced_catalog()
    del catalog["plants"][-1]["sources"][fact]

    with pytest.raises(ValueError, match=f"no source for: {fact}"):
        load_plants(catalog)

    assert client.get("/plants/").json()["count"] == 3


def trait_codes():
    with psycopg.connect() as connection:
        rows = connection.execute(
            "SELECT value_code FROM plant_trait_value_translations GROUP BY 1 HAVING count(*) = 2"
        )
        return {code for (code,) in rows}


def test_new_trait_labels_exist(client):
    assert {"purple", "herb", "grass", "palm"} <= trait_codes()


def test_existing_catalog_keeps_its_data(database):
    create_unversioned_catalog()
    before = plant_names()

    command.stamp(ALEMBIC, "0001")
    command.upgrade(ALEMBIC, "head")

    assert len(before) == 3
    assert plant_names() == before
    assert {"purple", "herb", "grass", "palm"} <= trait_codes()
    with psycopg.connect() as connection:
        statuses = connection.execute("SELECT DISTINCT review_status FROM plants").fetchall()
    assert statuses == [("demo",)]


def test_unstamped_catalog_is_left_unchanged(database):
    create_unversioned_catalog()
    before = plant_names()

    with pytest.raises(ProgrammingError, match="already exists"):
        command.upgrade(ALEMBIC, "head")

    assert plant_names() == before
    with psycopg.connect() as connection:
        assert connection.execute("SELECT to_regclass('alembic_version')").fetchone() == (None,)


def test_unencrypted_server_is_refused_by_default(database, monkeypatch):
    monkeypatch.delenv("PGSSLMODE")

    with pytest.raises(OperationalError):
        command.upgrade(ALEMBIC, "head")
