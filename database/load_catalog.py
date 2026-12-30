import json
from pathlib import Path

from sqlalchemy import Connection, text

from postgres import postgres_engine

CATALOG = Path(__file__).parent / "catalog" / "plants.json"
TEXT_FACTS = ("common_name", "description", "native_habitat", "toxicity_information", "uses")


def check_sources(plant: dict) -> None:
    optional = (*TEXT_FACTS, "seasons")
    facts = {"family", *plant["traits"], *(fact for fact in optional if fact in plant)}
    unsourced = sorted(fact for fact in facts if not plant["sources"].get(fact))
    if unsourced:
        raise ValueError(f"{plant['scientific_name']} has no source for: {', '.join(unsourced)}")


def save_plant(connection: Connection, plant: dict) -> str | None:
    return connection.execute(text("""
        INSERT INTO plants (scientific_name, common_name, family, review_status)
        VALUES (:scientific_name, :common_name, :family, 'sourced')
        ON CONFLICT (scientific_name) DO UPDATE SET
            common_name = EXCLUDED.common_name,
            family = EXCLUDED.family,
            description = NULL,
            native_habitat = NULL,
            toxicity_information = NULL,
            care_instructions = NULL,
            review_status = EXCLUDED.review_status
        WHERE plants.review_status <> 'approved'
        RETURNING id
    """), {
        "scientific_name": plant["scientific_name"],
        "common_name": plant["common_name"]["en"],
        "family": plant["family"],
    }).scalar()


def save_seasons(connection: Connection, plant_id: str, seasons: list[dict]) -> None:
    for season in seasons:
        connection.execute(text("""
            INSERT INTO plant_seasons (plant_id, kind, place_ar, place_en, months)
            VALUES (:id, :kind, :place_ar, :place_en, :months)
        """), {
            "id": plant_id,
            "kind": season["kind"],
            "place_ar": season["place"]["ar"],
            "place_en": season["place"]["en"],
            "months": season["months"],
        })


def replace_details(connection: Connection, plant_id: str, plant: dict, titles: dict) -> None:
    for table in ("plant_translations", "plant_trait_values", "plant_seasons",
                  "plant_sources", "plant_images"):
        connection.execute(text(f"DELETE FROM {table} WHERE plant_id = :id"), {"id": plant_id})

    connection.execute(text("""
        INSERT INTO plant_translations (plant_id, language_code, common_name,
            description, native_habitat, toxicity_information, uses)
        VALUES (:id, :language, :common_name, :description, :native_habitat,
            :toxicity_information, :uses)
    """), [
        {
            "id": plant_id,
            "language": language,
            **{fact: plant.get(fact, {}).get(language) for fact in TEXT_FACTS},
        }
        for language in ("ar", "en")
    ])
    connection.execute(text("""
        INSERT INTO plant_trait_values (plant_id, trait_id, trait_value)
        SELECT :id, t.id, :value FROM plant_traits t WHERE t.trait_name = :trait
    """), [
        {"id": plant_id, "trait": trait, "value": value}
        for trait, values in plant["traits"].items()
        for value in values
    ])
    save_seasons(connection, plant_id, plant.get("seasons", []))
    connection.execute(text("""
        INSERT INTO plant_sources (plant_id, fact, title, url)
        VALUES (:id, :fact, :title, :url)
    """), [
        {"id": plant_id, "fact": fact, "title": titles[url], "url": url}
        for fact, urls in plant["sources"].items()
        for url in urls
    ])
    connection.execute(text("""
        INSERT INTO plant_images (plant_id, image_url, image_type, attribution,
            photographer, license, source_url)
        VALUES (:id, :image_url, :image_type, :attribution,
            :photographer, :license, :source_url)
    """), {"id": plant_id, **plant["image"]})


def load_catalog(connection: Connection, catalog: dict) -> list[str]:
    for plant in catalog["plants"]:
        check_sources(plant)

    loaded = []
    for plant in catalog["plants"]:
        plant_id = save_plant(connection, plant)
        if plant_id is not None:
            replace_details(connection, plant_id, plant, catalog["source_titles"])
            loaded.append(plant["scientific_name"])
    return loaded


def main() -> None:
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    with postgres_engine().begin() as connection:
        loaded = load_catalog(connection, catalog)
    print(f"Loaded {len(loaded)} of {len(catalog['plants'])} plants. Approved plants are kept.")


if __name__ == "__main__":
    main()
