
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