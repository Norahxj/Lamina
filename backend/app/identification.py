import json
import logging
from dataclasses import dataclass
from pathlib import Path

import httpx2


PLANTNET_URL = "https://my-api.plantnet.org/v2/identify/all"
MAX_CANDIDATES = 5
MAX_IMAGES = 3

NAMES_BY_SOURCE = json.loads(
    Path(__file__).with_name("arabic_names.json").read_text(encoding="utf-8")
)
ARABIC_NAMES = {}
for names in NAMES_BY_SOURCE.values():
    ARABIC_NAMES.update(names)

logging.getLogger("httpx2").setLevel(logging.WARNING)


class IdentificationUnavailable(Exception):
    pass


class QuotaExceeded(Exception):
    pass


@dataclass(frozen=True)
class Candidate:
    scientific_name: str
    english_name: str | None
    score: float
    images: list[dict]


def identify_with_plantnet(photo: bytes, media_type: str, api_key: str) -> list[Candidate]:
    try:
        response = httpx2.post(
            PLANTNET_URL,
            params={
                "api-key": api_key,
                "lang": "en",
                "nb-results": MAX_CANDIDATES,
                "include-related-images": "true",
            },
            files={"images": ("photo", photo, media_type)},
            data={"organs": "auto"},
            timeout=httpx2.Timeout(12, connect=3),
        )
    except httpx2.HTTPError:
        raise IdentificationUnavailable from None

    if response.status_code == 404:
        return []
    if response.status_code == 429:
        raise QuotaExceeded
    if response.status_code != 200:
        raise IdentificationUnavailable
    try:
        return [_candidate(result) for result in response.json()["results"][:MAX_CANDIDATES]]
    except (AttributeError, KeyError, TypeError, ValueError):
        raise IdentificationUnavailable from None


def _candidate(result: dict) -> Candidate:
    species = result["species"]
    common_names = species.get("commonNames") or [None]
    return Candidate(
        scientific_name=species["scientificNameWithoutAuthor"],
        english_name=common_names[0],
        score=min(max(float(result["score"]), 0.0), 1.0),
        images=_similar_images(result.get("images") or []),
    )


def _similar_images(plantnet_images: list[dict]) -> list[dict]:
    images = []
    for image in plantnet_images:
        url = (image.get("url") or {}).get("m") or ""
        credit = image.get("citation")
        if url.startswith("https://") and credit:
            images.append({"url": url, "credit": credit})
    return images[:MAX_IMAGES]
