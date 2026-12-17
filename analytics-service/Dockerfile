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
# O boto3 original precisa receber os endpoints explicitamente.
RUN sed -i 's/session.client("sqs")/session.client("sqs", endpoint_url=os.getenv("AWS_ENDPOINT_URL_SQS"))/; s/session.client("dynamodb")/session.client("dynamodb", endpoint_url=os.getenv("AWS_ENDPOINT_URL_DYNAMODB"))/' app.py
USER 10001:10001
EXPOSE 8005
HEALTHCHECK --interval=5s --timeout=3s --retries=12 CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:${PORT:-8005}/health', timeout=2)"
CMD exec gunicorn --bind "0.0.0.0:${PORT:-8005}" --workers 1 app:app
