import logging
import sys
from unittest.mock import patch

import httpx2
import pytest

from tests.test_catalog import OTHER, client  # noqa: F401


JPEG = b"\xff\xd8\xff" + b"photo"
KEY = "private-plantnet-key"
HEADERS = {"Content-Type": "image/jpeg"}
PLANTNET_RESULTS = {"results": [
    {"score": 0.8, "species": {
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


def identify(client, content=JPEG, headers=HEADERS):  # noqa: F811
    return client.post("/plants/identify?lang=en", content=content, headers=headers)


def test_candidates_link_to_catalog(keyed_client):
    with patch("httpx2.post", return_value=httpx2.Response(200, json=PLANTNET_RESULTS)) as post:
        response = identify(keyed_client)
    assert response.status_code == 200
    assert response.json() == {"language": "en", "count": 2, "candidates": [
        {"scientific_name": "calotropis procera", "common_name": "Apple",
         "score": 0.8, "plant_id": OTHER},
        {"scientific_name": "Unlisted species", "common_name": None,
         "score": 0.1, "plant_id": None},
    ]}
    sent = post.call_args.kwargs
    assert sent["params"]["lang"] == "en"
    assert sent["files"]["images"][1:] == (JPEG, "image/jpeg")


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
        assert identify_with_plantnet(JPEG, "image/jpeg", "ar", KEY) == []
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
