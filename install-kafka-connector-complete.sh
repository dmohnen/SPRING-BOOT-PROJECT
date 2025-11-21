#!/bin/bash
# Install complete Kafka connector setup for Flink 2.1.1
# Includes both SQL connector and base connector

set -e

FLINK_VERSION="2.1.1"
CONNECTOR_VERSION="4.0.1-2.0"
SQL_CONNECTOR_JAR="flink-sql-connector-kafka-${CONNECTOR_VERSION}.jar"
BASE_CONNECTOR_JAR="flink-connector-kafka-${CONNECTOR_VERSION}.jar"

MAVEN_BASE="https://repo1.maven.org/maven2/org/apache/flink/flink-connector-kafka/${CONNECTOR_VERSION}"
SQL_MAVEN_BASE="https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/${CONNECTOR_VERSION}"

CONTAINER_LIB="/opt/flink/lib"

echo "=== Installing Complete Kafka Connector Setup for Flink ${FLINK_VERSION} ==="
echo ""

# Check if SQL Gateway container exists
if ! podman ps -a | grep -q sql-gateway; then
    echo "Error: SQL Gateway container 'sql-gateway' not found"
    echo "Start it first: ./start-sql-gateway-reliable.sh"
    exit 1
fi

cd /tmp
rm -f flink-*-kafka-*.jar

echo "1. Downloading base Kafka connector..."
curl -L -o "$BASE_CONNECTOR_JAR" "${MAVEN_BASE}/${BASE_CONNECTOR_JAR}" 2>&1 | tail -3

if [ ! -f "$BASE_CONNECTOR_JAR" ]; then
    echo "Error: Failed to download base connector"
    exit 1
fi

BASE_SIZE=$(stat -f%z "$BASE_CONNECTOR_JAR" 2>/dev/null || stat -c%s "$BASE_CONNECTOR_JAR" 2>/dev/null || echo 0)
if [ "$BASE_SIZE" -lt 100000 ]; then
    echo "Error: Base connector file too small ($BASE_SIZE bytes)"
    exit 1
fi
# Note: Base connector may be smaller than SQL connector (typically 300-400KB)

echo "✓ Base connector: $BASE_SIZE bytes"

echo ""
echo "2. Downloading SQL Kafka connector..."
if [ ! -f "$SQL_CONNECTOR_JAR" ]; then
    curl -L -o "$SQL_CONNECTOR_JAR" "${SQL_MAVEN_BASE}/${SQL_CONNECTOR_JAR}" 2>&1 | tail -3
fi

if [ -f "$SQL_CONNECTOR_JAR" ]; then
    SQL_SIZE=$(stat -f%z "$SQL_CONNECTOR_JAR" 2>/dev/null || stat -c%s "$SQL_CONNECTOR_JAR" 2>/dev/null || echo 0)
    if [ "$SQL_SIZE" -gt 1000000 ]; then
        echo "✓ SQL connector: $SQL_SIZE bytes"
    fi
fi

echo ""
echo "3. Installing to SQL Gateway container..."

# Install base connector
echo "Installing base connector..."
podman cp "$BASE_CONNECTOR_JAR" "sql-gateway:${CONTAINER_LIB}/"

# Install SQL connector if we have it
if [ -f "$SQL_CONNECTOR_JAR" ] && [ "$SQL_SIZE" -gt 1000000 ]; then
    echo "Installing SQL connector..."
    podman cp "$SQL_CONNECTOR_JAR" "sql-gateway:${CONTAINER_LIB}/"
fi

echo ""
echo "4. Verifying installation..."
podman exec sql-gateway ls -lh "${CONTAINER_LIB}/" | grep -i kafka

echo ""
echo "5. Restarting SQL Gateway..."
podman restart sql-gateway
sleep 10

if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ SQL Gateway restarted and running"
    echo ""
    echo "=== Installation Complete ==="
    echo ""
    echo "Installed connectors:"
    podman exec sql-gateway ls -lh "${CONTAINER_LIB}/" | grep -i kafka
    echo ""
    echo "You can now use Kafka connector in your queries!"
else
    echo "⚠ SQL Gateway restarted but may not be fully ready yet"
    echo "Wait a few seconds and check: curl http://localhost:8083/info"
fi

