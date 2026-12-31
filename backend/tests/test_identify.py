import logging
import re
import sys
from unittest.mock import patch

import httpx2
import pytest

from tests.test_catalog import OTHER, client  # noqa: F401


JPEG = b"\xff\xd8\xff" + b"photo"
KEY = "private-plantnet-key"
HEADERS = {"Content-Type": "image/jpeg"}
PHOTO = {"url": {"m": "https://bs.plantnet.org/image/m/1"}, "citation": "Sara / Pl@ntNet, cc-by-sa"}
PLANTNET_RESULTS = {"results": [
    {"score": 0.8, "images": [PHOTO], "species": {
        "scientificNameWithoutAuthor": "calotropis procera", "commonNames": ["Service name"]}},
    {"score": 0.1, "species": {
        "scientificNameWithoutAuthor": "Unlisted species", "commonNames": []}},
]}


@pytest.fixture
def keyed_client(client):  # noqa: F811
    settings = sys.modules["app.database"].settings
    object.__setattr__(settings, "plantnet_api_key", KEY)
    yield client
    object.__setattr__(settings, "plantnet_api_key", None)


def identify(client, content=JPEG, headers=HEADERS, lang="en"):  # noqa: F811
    return client.post(f"/plants/identify?lang={lang}", content=content, headers=headers)


def identify_one(client, scientific_name, lang="ar", **result):  # noqa: F811
    species = {"scientificNameWithoutAuthor": scientific_name, "commonNames": ["Service name"]}
    reply = {"results": [{"score": 0.9, "species": species, **result}]}
    with patch("httpx2.post", return_value=httpx2.Response(200, json=reply)):
        response = identify(client, lang=lang)
    assert response.status_code == 200
    return response.json()["candidates"][0]


def test_candidates_link_to_catalog(keyed_client):
    with patch("httpx2.post", return_value=httpx2.Response(200, json=PLANTNET_RESULTS)) as post:
        response = identify(keyed_client)
    assert response.status_code == 200
    assert response.json() == {"language": "en", "count": 2, "candidates": [
        {"scientific_name": "calotropis procera", "common_name": "Apple",
         "english_name": "Service name", "score": 0.8, "plant_id": OTHER,
         "images": [{"url": PHOTO["url"]["m"], "credit": PHOTO["citation"]}]},
        {"scientific_name": "Unlisted species", "common_name": None,
         "english_name": None, "score": 0.1, "plant_id": None, "images": []},
    ]}
    sent = post.call_args.kwargs
    assert sent["params"]["lang"] == "en"
    assert sent["params"]["include-related-images"] == "true"
    assert sent["files"]["images"][1:] == (JPEG, "image/jpeg")


@pytest.mark.parametrize("scientific_name,arabic_name", [
    ("Ziziphus spina-christi", "سدر"),
    ("Pergularia tomentosa", "غلقة، لبن الحمارة"),
    ("Unlisted species", "Service name"),
])
def test_arabic_name_comes_with_english(keyed_client, scientific_name, arabic_name):
    candidate = identify_one(keyed_client, scientific_name)
    assert candidate["common_name"] == arabic_name
    assert candidate["english_name"] == "Service name"


def test_catalog_fills_missing_english_name(keyed_client):
    species = {"scientificNameWithoutAuthor": "Ziziphus spina-christi", "commonNames": []}
    assert identify_one(keyed_client, "", species=species)["english_name"] == "Base"


def test_english_results_have_no_arabic_name(keyed_client):
    candidate = identify_one(keyed_client, "Pergularia tomentosa", lang="en")
    assert candidate["common_name"] == "Service name"


def test_photos_without_link_or_credit_are_skipped(keyed_client):
    broken = [
        {**PHOTO, "url": None}, {**PHOTO, "url": {}}, {**PHOTO, "citation": ""},
        {**PHOTO, "url": {"m": "http://example.org/1.jpg"}},
    ]
    candidate = identify_one(keyed_client, "Unlisted species", images=broken + [PHOTO] * 4)
    assert len(candidate["images"]) == 3
    assert identify_one(keyed_client, "Unlisted species", images=None)["images"] == []


def test_arabic_names_file():
    from app.identification import ARABIC_NAMES

    for scientific_name, arabic_name in ARABIC_NAMES.items():
        assert scientific_name == scientific_name.lower().strip()
        assert re.fullmatch(r"[\u0621-\u0652 ،]+", arabic_name)


def test_pending_plant_is_not_linked(keyed_client):
    results = {"results": [{"score": 0.9, "species": {
        "scientificNameWithoutAuthor": "Lavandula dentata", "commonNames": []}}]}
    with patch("httpx2.post", return_value=httpx2.Response(200, json=results)):
        candidate = identify(keyed_client).json()["candidates"][0]
    assert candidate["plant_id"] is None
    assert candidate["common_name"] is None


@pytest.mark.parametrize("reply,status", [
    (httpx2.Response(404, json={"message": "Species not found"}), 200),
    (httpx2.Response(429), 429),
    (httpx2.Response(401), 503),
    (httpx2.Response(200, json={"unexpected": True}), 503),
    (httpx2.Response(200, json={"results": [None]}), 503),
    (httpx2.Response(200, content=b"not json"), 503),
])
def test_plantnet_replies(keyed_client, reply, status):
    with patch("httpx2.post", return_value=reply):
        response = identify(keyed_client)
    assert response.status_code == status
    if status == 200:
        assert response.json()["candidates"] == []


def test_failure_hides_key(keyed_client, caplog):
    failure = httpx2.ConnectError(f"failed for ?api-key={KEY}")
    with caplog.at_level(logging.DEBUG), patch("httpx2.post", side_effect=failure):
        response = identify(keyed_client)
    assert response.status_code == 503
    assert KEY not in response.text and KEY not in caplog.text


def test_request_logging_hides_key(keyed_client, caplog):
    from app.identification import identify_with_plantnet

    real_client = httpx2.Client

    def offline_client(**options):
        transport = httpx2.MockTransport(lambda _: httpx2.Response(404))
        return real_client(transport=transport, timeout=options.get("timeout"))

    with (
        caplog.at_level(logging.INFO),
        patch("httpx2._api.Client", side_effect=offline_client) as created,
    ):
        assert identify_with_plantnet(JPEG, "image/jpeg", KEY) == []
    created.assert_called_once()
    assert KEY not in caplog.text


@pytest.mark.parametrize("content,media_type,status", [
    (b"GIF89a", "image/gif", 415),
    (b"plain text", "image/jpeg", 400),
    (b"", "image/png", 400),
    (JPEG + b"x" * (4 * 1024 * 1024), "image/jpeg", 413),
])
def test_invalid_photo_never_leaves(keyed_client, content, media_type, status):
    with patch("httpx2.post") as post:
        response = identify(keyed_client, content, {"Content-Type": media_type})
        post.assert_not_called()
    assert response.status_code == status


def test_missing_key_is_unavailable(client):  # noqa: F811
    with patch("httpx2.post") as post:
        assert identify(client).status_code == 503
        post.assert_not_called()
