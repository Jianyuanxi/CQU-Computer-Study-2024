# 四个镜像：docker build -f docker/Dockerfile --target web|flink|mysql|kafka
FROM python:3.13.9-slim-bookworm AS web
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 TZ=CST-8 DATA_ER_CONFIG=/config/config.toml
WORKDIR /app
COPY docker/requirements.lock .
ARG PIP_INDEX=https://pypi.org/simple
RUN pip install --no-cache-dir -i ${PIP_INDEX} -r requirements.lock
RUN useradd -m app && mkdir /config && chown app /config
COPY server server
COPY tests tests
COPY data data
COPY web web
USER app
CMD ["python", "-m", "uvicorn", "server.app:app", "--host", "0.0.0.0", "--port", "8600", "--log-level", "warning"]

FROM flink:1.20.5-java17 AS flink
COPY flink/lib/flink-sql-connector-kafka-3.4.0-1.20.jar flink/lib/flink-connector-jdbc-3.4.0-1.20.jar flink/lib/mysql-connector-j-8.4.0.jar /opt/flink/lib/
RUN mkdir /flink-state && chown flink:flink /flink-state

FROM mysql:8.4 AS mysql
COPY sql/init.sql /docker-entrypoint-initdb.d/init.sql

FROM apache/kafka:3.9.1 AS kafka
