import logging
import re
from secrets import compare_digest

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app.catalog import PUBLISHED
from app.database import engine, settings
from app.routers import identify, plants


logger = logging.getLogger(__name__)
if settings.production:
    # Uvicorn's default request line includes the complete search query.
    logging.getLogger("uvicorn.access").disabled = True

app = FastAPI(
    title="Lamina API",
    description="Backend API for the Lamina plant identification application.",
    version="0.1.0",
    openapi_url="/openapi.json" if settings.docs_enabled else None,
)


@app.exception_handler(RequestValidationError)
async def validation_error(request: Request, exc: RequestValidationError):
    # Keep field locations and constraints without echoing input or context.
    errors = []
    for error in exc.errors():
        message = "Invalid plant ID" if error["loc"] == ("path", "plant_id") else error["msg"]
        errors.append({"loc": error["loc"], "type": error["type"], "msg": message})
    return JSONResponse(status_code=422, content={"detail": errors})


@app.middleware("http")
async def protect_request(request: Request, call_next):
    # Bound work before query parsing. Allow four fully percent-encoded
    # Unicode trait values plus their keys and language.
    query = request.scope["query_string"]
    if len(query) > 8192:
        return JSONResponse(status_code=414, content={"detail": "Query string too long"})
    if query.count(b"&") >= 16:
        return JSONResponse(status_code=400, content={"detail": "Too many query parameters"})
    if re.search(rb"%(?![0-9a-fA-F]{2})", query):
        return JSONResponse(status_code=400, content={"detail": "Invalid query encoding"})
    params = request.query_params
    if len(params.multi_items()) != len(params):
        return JSONResponse(status_code=400, content={"detail": "Duplicate query parameter"})

    # Handle failures before the server can log an exception and its SQL.
    try:
        return await call_next(request)
    except Exception as exc:
        if isinstance(exc, (SQLAlchemyError, OSError)):
            status, message = 503, "Catalog unavailable"
        else:
            status, message = 500, "Internal server error"
        if settings.production:
            logger.error("Request failed (HTTP %d)", status)
        else:
            route = getattr(request.scope.get("route"), "path", "unknown route")
            logger.error("HTTP %d on %s (%s)", status, route, type(exc).__name__)
        return JSONResponse(status_code=status, content={"detail": message})


# Keep CORS outside validation so approved clients can read validation errors.
if settings.origins:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.origins,
        allow_methods=["GET", "POST"],
        allow_headers=["Content-Type"],
    )


async def identification_response(request: Request, call_next):
    if request.method != "POST":
        return JSONResponse(
            status_code=405, content={"detail": "Method not allowed"}, headers={"Allow": "POST"}
        )
    length = request.headers.get("content-length", "")
    if "transfer-encoding" in request.headers or not re.fullmatch(r"[0-9]{1,8}", length):
        return JSONResponse(status_code=411, content={"detail": "Content-Length required"})
    if int(length) > identify.MAX_PHOTO_BYTES:
        return JSONResponse(status_code=413, content={"detail": "Photo is larger than 4 MB"})
    return await call_next(request)


if settings.production:
    @app.middleware("http")
    async def authenticate_origin(request: Request, call_next):
        # Outermost guard, including CORS, slash redirects and future routes.
        # Consume the credential here so handlers never see it.
        headers = request.scope["headers"]
        name = b"x-lamina-origin-token"
        tokens = [value for key, value in headers if key.lower() == name]
        request.scope["headers"] = [(k, v) for k, v in headers if k.lower() != name]
        probe = (
            request.method == "GET"
            and request.scope["path"] == "/health"
            and not request.scope["query_string"]
        )
        authenticated = (
            settings.origin_token
            and len(tokens) == 1
            and compare_digest(tokens[0], settings.origin_token)
        )
        if not probe and not authenticated:
            response = JSONResponse(status_code=403, content={"detail": "Forbidden"})
        elif request.scope["path"] == "/plants/identify":
            response = await identification_response(request, call_next)
        elif request.method != "GET":
            response = JSONResponse(
                status_code=405, content={"detail": "Method not allowed"}, headers={"Allow": "GET"}
            )
        elif "transfer-encoding" in request.headers or request.headers.get("content-length", "0") != "0":
            response = JSONResponse(status_code=413, content={"detail": "Request body not allowed"})
        else:
            response = await call_next(request)
        response.headers["Cache-Control"] = "private, no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response


app.include_router(plants.router)
app.include_router(identify.router)


@app.get("/")
def root():
    return {
        "message": "Welcome to Lamina API",
        "status": "running",
    }


@app.get("/health")
def health_check():
    return {"status": "healthy"}


# One bounded read per table in a single round trip. The first column requires
# a populated catalog. The other tables must be readable but can be empty.
_CATALOG_PROBE = text(f"""
    SELECT EXISTS (SELECT 1 FROM plants p WHERE {PUBLISHED}),
           EXISTS (SELECT 1 FROM plant_translations),
           EXISTS (SELECT 1 FROM plant_traits),
           EXISTS (SELECT 1 FROM plant_trait_values),
           EXISTS (SELECT 1 FROM plant_trait_translations),
           EXISTS (SELECT 1 FROM plant_trait_value_translations),
           EXISTS (SELECT 1 FROM plant_seasons),
           EXISTS (SELECT 1 FROM plant_sources),
           EXISTS (SELECT 1 FROM plant_images),
           EXISTS (SELECT 1 FROM plant_distributions),
           EXISTS (SELECT 1 FROM regions)
""")


@app.get("/ready", responses={503: {"description": "Catalog unavailable"}})
def readiness():
    """Check catalog access without returning database diagnostics."""
    try:
        with engine.connect() as connection:
            if connection.execute(_CATALOG_PROBE).scalar_one():
                return {"status": "ready"}
    except (SQLAlchemyError, OSError):
        pass
    return JSONResponse(status_code=503, content={"status": "unavailable"})
