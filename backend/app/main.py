
import os

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.routers import plants


app = FastAPI(
    title="Lamina API",
    description="Backend API for the Lamina plant identification application.",
    version="0.1.0"
)

origins = [
    origin.strip()
    for origin in os.getenv("LAMINA_CORS_ORIGINS", "").split(",")
    if origin.strip()
]
if "*" in origins:
    raise ValueError("LAMINA_CORS_ORIGINS requires explicit origins")
if origins:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=origins,
        allow_methods=["GET"],
    )

app.include_router(plants.router)


@app.get("/")
def root():
    return {
        "message": "Welcome to Lamina API",
        "status": "running"
    }


@app.get("/health")
def health_check():
    return {
        "status": "healthy"
    }
