
from fastapi import FastAPI

from app.routers import plants


app = FastAPI(
    title="Lamina API",
    description="Backend API for the Lamina plant identification application.",
    version="0.1.0"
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