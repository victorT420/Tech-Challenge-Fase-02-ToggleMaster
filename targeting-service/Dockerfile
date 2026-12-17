FROM python:3.11-slim AS build
WORKDIR /build
COPY requirements.txt .
# Flask 2.2.2 usa APIs removidas no Werkzeug 3.
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt Werkzeug==2.3.8 "setuptools<81"

FROM python:3.11-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
COPY --from=build /install /usr/local
COPY app.py .
USER 10001:10001
EXPOSE 8003
HEALTHCHECK --interval=5s --timeout=3s --retries=12 CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:${PORT:-8003}/health', timeout=2)"
CMD exec gunicorn --bind "0.0.0.0:${PORT:-8003}" --workers 2 app:app
