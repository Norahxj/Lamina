FROM python:3.13.18-slim AS runtime
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /srv/backend
COPY backend/requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
RUN useradd --no-create-home --uid 10001 lamina

FROM runtime AS setup
WORKDIR /srv/database
COPY database/requirements-migrations.txt ./
RUN pip install --no-cache-dir -r requirements-migrations.txt
COPY database/ ./
USER lamina
CMD ["sh", "-c", "python -m alembic upgrade head && python sample_data.py && python load_catalog.py"]

FROM runtime AS api
COPY backend/app ./app
USER lamina
EXPOSE 8001
HEALTHCHECK --interval=5s --timeout=3s --retries=10 CMD ["python", "-c", "from urllib.request import urlopen; urlopen('http://127.0.0.1:8001/health', timeout=2)"]
CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8001", "--no-access-log"]
