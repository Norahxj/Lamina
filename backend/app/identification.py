import logging
from dataclasses import dataclass

import httpx2


PLANTNET_URL = "https://my-api.plantnet.org/v2/identify/all"
MAX_CANDIDATES = 5

logging.getLogger("httpx2").setLevel(logging.WARNING)


class IdentificationUnavailable(Exception):
    pass


class QuotaExceeded(Exception):
    pass


@dataclass(frozen=True)
class Candidate:
    scientific_name: str
    common_name: str | None
    score: float


def identify_with_plantnet(
    photo: bytes, media_type: str, lang: str, api_key: str
) -> list[Candidate]:
    try:
        response = httpx2.post(
            PLANTNET_URL,
            params={"api-key": api_key, "lang": lang, "nb-results": MAX_CANDIDATES},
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
    except (KeyError, TypeError, ValueError):
        raise IdentificationUnavailable from None


def _candidate(result: dict) -> Candidate:
    species = result["species"]
    common_names = species.get("commonNames") or [None]
    return Candidate(
        scientific_name=species["scientificNameWithoutAuthor"],
        common_name=common_names[0],
        score=min(max(float(result["score"]), 0.0), 1.0),
    )
