import logging
import re

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app.database import engine, settings
from app.routers import plants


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


# Keep CORS outside the request guard so approved clients can read errors.
if settings.origins:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.origins,
        allow_methods=["GET"],
    )

app.include_router(plants.router)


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
_CATALOG_PROBE = text("""
    SELECT EXISTS (SELECT 1 FROM plants),
           EXISTS (SELECT 1 FROM plant_translations),
           EXISTS (SELECT 1 FROM plant_traits),
           EXISTS (SELECT 1 FROM plant_trait_values),
           EXISTS (SELECT 1 FROM plant_trait_translations),
           EXISTS (SELECT 1 FROM plant_trait_value_translations),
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
