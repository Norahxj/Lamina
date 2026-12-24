from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app.database import engine, settings
from app.routers import plants


app = FastAPI(
    title="Lamina API",
    description="Backend API for the Lamina plant identification application.",
    version="0.1.0",
)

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
