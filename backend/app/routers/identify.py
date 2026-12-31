import logging
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy import bindparam, text

from app.catalog import PUBLISHED
from app.database import engine, settings
from app.identification import (
    ARABIC_NAMES,
    IdentificationUnavailable,
    QuotaExceeded,
    identify_with_plantnet,
)


MAX_PHOTO_BYTES = 4 * 1024 * 1024
SIGNATURES = {"image/jpeg": b"\xff\xd8\xff", "image/png": b"\x89PNG\r\n\x1a\n"}

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/plants", tags=["Identification"])


async def read_photo(request: Request) -> tuple[bytes, str]:
    media_type = request.headers.get("content-type", "").lower()
    if media_type not in SIGNATURES:
        raise HTTPException(status_code=415, detail="Send a JPEG or PNG photo")
    photo = bytearray()
    async for chunk in request.stream():
        photo += chunk
        if len(photo) > MAX_PHOTO_BYTES:
            raise HTTPException(status_code=413, detail="Photo is larger than 4 MB")
    if not photo.startswith(SIGNATURES[media_type]):
        raise HTTPException(status_code=400, detail="Photo data does not match its type")
    return bytes(photo), media_type


@router.post("/identify")
def identify_plant(
    photo: Annotated[tuple[bytes, str], Depends(read_photo)],
    lang: Literal["ar", "en"] = "ar",
):
    if settings.plantnet_api_key is None:
        raise HTTPException(status_code=503, detail="Identification unavailable")
    try:
        candidates = identify_with_plantnet(*photo, settings.plantnet_api_key)
    except QuotaExceeded:
        logger.warning("Pl@ntNet daily quota reached")
        raise HTTPException(status_code=429, detail="Identification limit reached") from None
    except IdentificationUnavailable:
        logger.warning("Pl@ntNet request failed")
        raise HTTPException(status_code=503, detail="Identification unavailable") from None

    plants = _catalog_plants([c.scientific_name for c in candidates], lang)
    rows = []
    for candidate in candidates:
        name = candidate.scientific_name.lower()
        plant = plants.get(name)
        arabic_name = ARABIC_NAMES.get(name) if lang == "ar" else None
        rows.append({
            "scientific_name": candidate.scientific_name,
            "common_name": (
                plant["common_name"] if plant else arabic_name or candidate.english_name
            ),
            "english_name": candidate.english_name or (plant and plant["english_name"]),
            "score": candidate.score,
            "plant_id": plant["id"] if plant else None,
            "images": candidate.images,
        })
    return {"language": lang, "count": len(rows), "candidates": rows}


def _catalog_plants(names: list[str], lang: str) -> dict:
    if not names:
        return {}
    query = text(f"""
        SELECT p.id, p.scientific_name,
            COALESCE(pt.common_name, p.common_name) AS common_name,
            p.common_name AS english_name
        FROM plants p
        LEFT JOIN plant_translations pt
            ON pt.plant_id = p.id AND pt.language_code = :lang
        WHERE LOWER(p.scientific_name) IN :names AND {PUBLISHED}
    """).bindparams(bindparam("names", expanding=True))
    parameters = {"names": [name.lower() for name in names], "lang": lang}
    with engine.connect() as connection:
        rows = connection.execute(query, parameters).mappings().all()
    return {row["scientific_name"].lower(): row for row in rows}
