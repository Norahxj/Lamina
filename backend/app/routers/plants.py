
from uuid import UUID
from fastapi import HTTPException
from typing import Literal

from fastapi import APIRouter, Query
from sqlalchemy import text

from app.database import engine


router = APIRouter(
    prefix="/plants",
    tags=["Plants"]
)


@router.get("/")
def get_plants(
    lang: Literal["ar", "en"] = Query(
        default="ar",
        description="Language for plant information"
    ),
    search: str | None = Query(
        default=None,
        min_length=1,
        description="Search by scientific or common name"
    )
):
    query_sql = """
        SELECT
            p.id,
            p.scientific_name,
            p.family,
            COALESCE(pt.common_name, p.common_name)
                AS common_name,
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
            ) AS care_instructions
        FROM plants p
        LEFT JOIN plant_translations pt
            ON p.id = pt.plant_id
            AND pt.language_code = :lang
    """

    parameters = {"lang": lang}

    if search is not None:
        query_sql += """
            WHERE (
                p.scientific_name ILIKE :pattern
                OR p.common_name ILIKE :pattern
                OR EXISTS (
                    SELECT 1
                    FROM plant_translations pt_search
                    WHERE pt_search.plant_id = p.id
                      AND pt_search.common_name ILIKE :pattern
                )
            )
        """

        parameters["pattern"] = f"%{search}%"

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
        "count": len(plants),
        "plants": plants
    }

@router.get("/search/by-traits")
def search_plants_by_traits(
    lang: Literal["ar", "en"] = "ar",
    leaf_color: str | None = None,
    flower_color: str | None = None,
    leaf_shape: str | None = None,
    plant_type: str | None = None
):
    filters = {
        "leaf_color": leaf_color,
        "flower_color": flower_color,
        "leaf_shape": leaf_shape,
        "plant_type": plant_type
    }

    query_sql = """
        SELECT
            p.id,
            p.scientific_name,
            p.family,
            COALESCE(pt.common_name, p.common_name)
                AS common_name
        FROM plants p
        LEFT JOIN plant_translations pt
            ON pt.plant_id = p.id
            AND pt.language_code = :lang
        WHERE TRUE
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
                  AND t.trait_name = '{trait_name}'
                  AND ptv.trait_value = :{parameter_name}
            )
        """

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
            text("""
                SELECT scientific_name
                FROM plants
                WHERE id = CAST(:plant_id AS UUID)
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