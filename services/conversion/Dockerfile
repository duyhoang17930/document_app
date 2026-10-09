FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    HOME=/tmp/conversion-home

RUN apt-get update \
    && apt-get install --no-install-recommends -y libreoffice-writer-nogui \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --home-dir /tmp/conversion-home --uid 10001 appuser \
    && mkdir -p /srv/app /srv/work \
    && chown -R appuser:appuser /srv/app /srv/work /tmp/conversion-home

WORKDIR /srv/app
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
COPY src ./src

USER appuser
EXPOSE 8080
CMD ["uvicorn", "src.app:app", "--host", "0.0.0.0", "--port", "8080"]
