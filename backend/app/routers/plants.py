import re
from collections import defaultdict
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, HTTPException, Query
from pydantic import AfterValidator
from sqlalchemy import text

from app.catalog import PUBLISHED
from app.database import engine


router = APIRouter(
    prefix="/plants",
    tags=["Plants"]
)


def _validate_text(value: str | None) -> str | None:
    if value is not None and (
        not value.strip() or re.search(r"[\x00-\x1f\x7f-\x9f\ufffd]", value)
    ):
        raise ValueError("Expected nonblank text without control characters")
    return value


# Match the schema limits without restricting Arabic or scientific names.
SearchTerm = Annotated[
    str | None,
    Query(min_length=1, max_length=255, description="Search by scientific or common name"),
    AfterValidator(_validate_text),
]
TraitValue = Annotated[
    str | None, Query(min_length=1, max_length=150), AfterValidator(_validate_text),
]


# Same order as the plant details, so cards and details show the same photo.
MAIN_IMAGE = """
            (
                SELECT i.image_url
                FROM plant_images i
                WHERE i.plant_id = p.id
                ORDER BY i.id
                LIMIT 1
            ) AS image_url
"""

PLANT_SELECT = f"""
        SELECT
            p.id,
            p.scientific_name,
            p.family,
            COALESCE(pt.common_name, p.common_name)
                AS common_name,
            p.common_name AS english_name,
            COALESCE(pt.description, p.description)
                AS description,
            COALESCE(pt.native_habitat, p.native_habitat)
                AS native_habitat,
            COALESCE(
                pt.toxicity_information,
                p.toxicity_information
            ) AS toxicity_information,
            COALESCE(
                pt.care_instructions,
                p.care_instructions
            ) AS care_instructions,
            pt.uses,
            p.review_status,
            p.reviewed_by,
            p.reviewed_on,
            {MAIN_IMAGE}
        FROM plants p
        LEFT JOIN plant_translations pt
            ON p.id = pt.plant_id
            AND pt.language_code = :lang
        WHERE {PUBLISHED}
    """

HABITATS = """
    SELECT v.plant_id, v.trait_value
    FROM plant_trait_values v
    JOIN plant_traits t ON t.id = v.trait_id
    WHERE t.trait_name = 'habitat'
    ORDER BY v.trait_value
"""


@router.get("/")
def get_plants(
    lang: Literal["ar", "en"] = Query(
        default="ar",
        description="Language for plant information"
    ),
    search: SearchTerm = None,
):
    query_sql = PLANT_SELECT
    parameters = {"lang": lang}

    if search is not None:
        query_sql += """
            AND EXISTS (
                SELECT 1
                FROM (
                    SELECT p.scientific_name AS name
                    UNION ALL
                    SELECT p.common_name
                    UNION ALL
                    SELECT pt_search.common_name
                    FROM plant_translations pt_search
                    WHERE pt_search.plant_id = p.id
                ) names
                WHERE strpos(
                    normalize_name(names.name),
                    NULLIF(normalize_name(:search), '')
                ) > 0
            )
        """

        parameters["search"] = search

    query_sql += " ORDER BY p.scientific_name"

    with engine.connect() as connection:
        results = connection.execute(
            text(query_sql),
            parameters
        )

        habitats = defaultdict(list)
        for plant_id, habitat in connection.execute(text(HABITATS)):
            habitats[plant_id].append(habitat)

        plants = [
            {**row, "habitats": habitats[row["id"]]}
            for row in results.mappings()
        ]

    return {
        "language": lang,
        "count": len(plants),
        "plants": plants
    }

@router.get("/search/by-traits")
def search_plants_by_traits(
    lang: Literal["ar", "en"] = "ar",
    leaf_color: TraitValue = None,
    flower_color: TraitValue = None,
    leaf_shape: TraitValue = None,
    plant_type: TraitValue = None,
    habitat: TraitValue = None,
):
    filters = {
        "leaf_color": leaf_color,
        "flower_color": flower_color,
        "leaf_shape": leaf_shape,
        "plant_type": plant_type,
        "habitat": habitat
    }

    query_sql = f"""
        SELECT
            p.id,
            p.scientific_name,
            p.family,
            COALESCE(pt.common_name, p.common_name)
                AS common_name,
            p.common_name AS english_name,
            p.review_status,
            {MAIN_IMAGE}
        FROM plants p
        LEFT JOIN plant_translations pt
            ON pt.plant_id = p.id
            AND pt.language_code = :lang
        WHERE {PUBLISHED}
    """

    parameters = {"lang": lang}
    applied_filters = {}

    for trait_name, value in filters.items():
        if value is None:
            continue

        # Parameter names are generated from fixed,
        # trusted Python field names.
        parameter_name = f"value_{trait_name}"

        query_sql += f"""
            AND EXISTS (
                SELECT 1
                FROM plant_trait_values ptv
                JOIN plant_traits t
                    ON t.id = ptv.trait_id
                WHERE ptv.plant_id = p.id
                  AND t.trait_name = :name_{trait_name}
                  AND ptv.trait_value = :{parameter_name}
            )
        """

        parameters[f"name_{trait_name}"] = trait_name
        parameters[parameter_name] = value
        applied_filters[trait_name] = value

    query_sql += " ORDER BY p.scientific_name"

    with engine.connect() as connection:
        results = connection.execute(
            text(query_sql),
            parameters
        )

        plants = [
            dict(row)
            for row in results.mappings()
        ]

    return {
        "language": lang,
        "filters": applied_filters,
        "count": len(plants),
        "plants": plants
    }

@router.get("/traits/options")
def get_trait_options(lang: Literal["ar", "en"] = "ar"):
    query = text(f"""
        SELECT DISTINCT t.id, t.trait_name,
            COALESCE(tt.display_name, t.trait_name) AS trait_label,
            v.trait_value AS value_code,
            COALESCE(vt.display_name, v.trait_value) AS value_label
        FROM plant_trait_values v
        JOIN plants p ON p.id = v.plant_id AND {PUBLISHED}
        JOIN plant_traits t ON t.id = v.trait_id
        LEFT JOIN plant_trait_translations tt
            ON tt.trait_id = t.id AND tt.language_code = :lang
        LEFT JOIN plant_trait_value_translations vt
            ON vt.trait_id = t.id AND vt.value_code = v.trait_value
            AND vt.language_code = :lang
        ORDER BY t.id, value_code
    """)
    groups = {}
    with engine.connect() as connection:
        for row in connection.execute(query, {"lang": lang}).mappings():
            group = groups.setdefault(row["trait_name"], {
                "trait_name": row["trait_name"],
                "trait_label": row["trait_label"],
                "values": [],
            })
            group["values"].append({
                "value_code": row["value_code"],
                "value_label": row["value_label"],
            })
    return {"language": lang, "count": len(groups), "traits": list(groups.values())}


@router.get("/{plant_id}/traits")
def get_plant_traits(
    plant_id: UUID,
    lang: Literal["ar", "en"] = Query(
        default="ar",
        description="Language for plant traits"
    )
):
    with engine.connect() as connection:

        plant = connection.execute(
            text(f"""
                SELECT p.scientific_name
                FROM plants p
                WHERE p.id = CAST(:plant_id AS UUID) AND {PUBLISHED}
            """),
            {"plant_id": str(plant_id)}
        ).mappings().first()

        if plant is None:
            raise HTTPException(
                status_code=404,
                detail="Plant not found"
            )

        query = text("""
            SELECT
                t.trait_name,
                COALESCE(
                    tt.display_name,
                    t.trait_name
                ) AS trait_label,
                ptv.trait_value AS value_code,
                COALESCE(
                    tvt.display_name,
                    ptv.trait_value
                ) AS value_label
            FROM plant_trait_values ptv

            JOIN plant_traits t
                ON ptv.trait_id = t.id

            LEFT JOIN plant_trait_translations tt
                ON t.id = tt.trait_id
                AND tt.language_code = :lang

            LEFT JOIN plant_trait_value_translations tvt
                ON t.id = tvt.trait_id
                AND ptv.trait_value = tvt.value_code
                AND tvt.language_code = :lang

            WHERE ptv.plant_id = CAST(:plant_id AS UUID)

            ORDER BY t.id, ptv.trait_value
        """)

        results = connection.execute(
            query,
            {
                "plant_id": str(plant_id),
                "lang": lang
            }
        )

        traits = [
            dict(row)
            for row in results.mappings()
        ]

    return {
        "plant_id": str(plant_id),
        "scientific_name": plant["scientific_name"],
        "language": lang,
        "count": len(traits),
        "traits": traits
    }


@router.get("/{plant_id}")
def get_plant(plant_id: UUID, lang: Literal["ar", "en"] = "ar"):
    params = {"plant_id": str(plant_id), "lang": lang}
    with engine.connect() as connection:
        plant = connection.execute(
            text(PLANT_SELECT + " AND p.id = CAST(:plant_id AS UUID)"),
            params,
        ).mappings().first()
        if plant is None:
            raise HTTPException(status_code=404, detail="Plant not found")

        sources = connection.execute(text("""
            SELECT fact, title, url
            FROM plant_sources
            WHERE plant_id = CAST(:plant_id AS UUID)
            ORDER BY fact, title
        """), params).mappings().all()
        images = connection.execute(text("""
            SELECT id, image_url, image_type, attribution, photographer, license, source_url
            FROM plant_images
            WHERE plant_id = CAST(:plant_id AS UUID)
            ORDER BY id
        """), params).mappings().all()
        seasons = connection.execute(text("""
            SELECT kind,
                CASE WHEN :lang = 'ar' THEN place_ar ELSE place_en END AS place,
                months
            FROM plant_seasons
            WHERE plant_id = CAST(:plant_id AS UUID)
            ORDER BY id
        """), params).mappings().all()
        distributions = connection.execute(text("""
            SELECT d.region_id,
                CASE WHEN :lang = 'ar' THEN r.name_ar ELSE r.name_en END AS region_name,
                d.occurrence_status, d.source, d.last_verified
            FROM plant_distributions d
            JOIN regions r ON r.id = d.region_id
            WHERE d.plant_id = CAST(:plant_id AS UUID)
            ORDER BY d.region_id
        """), params).mappings().all()

    return {
        "language": lang,
        "plant": {
            **plant,
            "sources": [dict(row) for row in sources],
            "images": [dict(row) for row in images],
            "seasons": [dict(row) for row in seasons],
            "distributions": [dict(row) for row in distributions],
        },
    }
