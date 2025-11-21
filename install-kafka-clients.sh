#!/bin/bash
# Install Kafka client libraries for Flink SQL Gateway

set -e

KAFKA_CLIENTS_VERSION="3.7.1"
KAFKA_CLIENTS_JAR="kafka-clients-${KAFKA_CLIENTS_VERSION}.jar"
MAVEN_URL="https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/${KAFKA_CLIENTS_VERSION}/${KAFKA_CLIENTS_JAR}"

CONTAINER_LIB="/opt/flink/lib"

echo "=== Installing Kafka Client Libraries ==="
echo ""

# Check if SQL Gateway container exists
if ! podman ps -a | grep -q sql-gateway; then
    echo "Error: SQL Gateway container 'sql-gateway' not found"
    exit 1
fi

# Check if already installed
if podman exec sql-gateway test -f "${CONTAINER_LIB}/${KAFKA_CLIENTS_JAR}" 2>/dev/null; then
    SIZE=$(podman exec sql-gateway stat -c%s "${CONTAINER_LIB}/${KAFKA_CLIENTS_JAR}" 2>/dev/null || echo 0)
    if [ "$SIZE" -gt 1000000 ]; then
        echo "✓ Kafka clients already installed: ${KAFKA_CLIENTS_JAR} ($SIZE bytes)"
        podman exec sql-gateway ls -lh "${CONTAINER_LIB}/${KAFKA_CLIENTS_JAR}"
        echo ""
        echo "If you're still getting errors, restart SQL Gateway:"
        echo "  podman restart sql-gateway"
        exit 0
    else
        echo "⚠ Existing file too small, reinstalling..."
        podman exec sql-gateway rm "${CONTAINER_LIB}/${KAFKA_CLIENTS_JAR}" 2>/dev/null || true
    fi
fi

echo "Downloading Kafka clients..."
cd /tmp
rm -f "$KAFKA_CLIENTS_JAR"

curl -L -o "$KAFKA_CLIENTS_JAR" "$MAVEN_URL" 2>&1 | tail -3

if [ ! -f "$KAFKA_CLIENTS_JAR" ]; then
    echo "Error: Failed to download Kafka clients"
    exit 1
fi

SIZE=$(stat -f%z "$KAFKA_CLIENTS_JAR" 2>/dev/null || stat -c%s "$KAFKA_CLIENTS_JAR" 2>/dev/null || echo 0)
if [ "$SIZE" -lt 1000000 ]; then
    echo "Error: Downloaded file too small ($SIZE bytes)"
    exit 1
fi

echo "✓ Downloaded: $SIZE bytes"
echo "Copying to SQL Gateway container..."
podman cp "$KAFKA_CLIENTS_JAR" "sql-gateway:${CONTAINER_LIB}/"

echo "Verifying installation..."
if podman exec sql-gateway test -f "${CONTAINER_LIB}/${KAFKA_CLIENTS_JAR}" 2>/dev/null; then
    podman exec sql-gateway ls -lh "${CONTAINER_LIB}/${KAFKA_CLIENTS_JAR}"
    echo ""
    echo "✓ Kafka clients installed successfully!"
    echo ""
    echo "Restarting SQL Gateway to load the library..."
    podman restart sql-gateway
    sleep 10
    
    if curl -s http://localhost:8083/info > /dev/null 2>&1; then
        echo "✓ SQL Gateway restarted and running"
        echo ""
        echo "You can now use Kafka connectors with full functionality!"
    else
        echo "⚠ SQL Gateway restarted but may not be fully ready yet"
        echo "Wait a few seconds and check: curl http://localhost:8083/info"
    fi
else
    echo "Error: Installation verification failed"
    exit 1
fi

echo ""
echo "=== Done ==="

