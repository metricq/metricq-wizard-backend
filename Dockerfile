FROM python:3.13-slim-trixie AS builder
LABEL maintainer="franz.hoepfner@tu-dresden.de"

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    git \
    wget \
    ca-certificates \
    build-essential \
    rustc \
    libssl-dev \
    && rm -rf /var/lib/apt/lists/*

RUN python -m venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH

# metricq < 6 imports pkg_resources, which was removed in setuptools 82
RUN pip install --no-cache-dir 'setuptools<81'

COPY . /src
WORKDIR /src

RUN pip install --no-cache-dir . gunicorn \
    ./metricq-wizard-plugin-source-bacnet \
    ./metricq-wizard-plugin-source-http \
    ./metricq-wizard-plugin-source-lmgd

RUN wget -O /wait-for-it.sh https://github.com/vishnubob/wait-for-it/raw/master/wait-for-it.sh \
    && chmod +x /wait-for-it.sh


FROM python:3.13-slim-trixie
LABEL maintainer="franz.hoepfner@tu-dresden.de"

RUN useradd -m metricq \
    && mkdir -p /home/metricq/wizard/config-backup \
    && chown -R metricq:metricq /home/metricq/wizard

COPY --from=builder /opt/venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH

COPY --from=builder --chown=metricq:metricq /src/api_doc /home/metricq/wizard/api_doc
COPY --from=builder --chown=metricq:metricq /wait-for-it.sh /home/metricq/

USER metricq
WORKDIR /home/metricq/wizard

EXPOSE 8000

ARG couchdb_url=http://admin:admin@localhost:5984
ENV COUCHDB_URL=$couchdb_url

ARG rabbitmq_url=amqp://admin:admin@localhost:5672
ENV RABBITMQ_URL=$rabbitmq_url

ARG rabbitmq_api_url=http://admin:admin@localhost:15672/api
ENV RABBITMQ_API_URL=$rabbitmq_api_url

ARG rabbitmq_data_host=/
ENV RABBITMQ_DATA_HOST=$rabbitmq_data_host

VOLUME /home/metricq/wizard/config-backup/

CMD gunicorn --bind=0.0.0.0:8000 --worker-class=aiohttp.GunicornWebWorker metricq_wizard_backend.main:create_app
