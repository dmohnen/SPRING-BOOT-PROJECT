#!/bin/bash
# Install Kafka connector for Flink SQL Gateway

set -e

FLINK_VERSION="2.1.1"
CONNECTOR_JAR="flink-sql-connector-kafka-${FLINK_VERSION}.jar"
MAVEN_URL="https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/${FLINK_VERSION}/${CONNECTOR_JAR}"
CONTAINER_PATH="/opt/flink/lib/${CONNECTOR_JAR}"

echo "=== Installing Kafka Connector for Flink ${FLINK_VERSION} ==="
echo ""

# Check if SQL Gateway container exists
if ! podman ps -a | grep -q sql-gateway; then
    echo "Error: SQL Gateway container 'sql-gateway' not found"
    echo "Start it first: ./start-sql-gateway-reliable.sh"
    exit 1
fi

# Check if already installed
if podman exec sql-gateway test -f "$CONTAINER_PATH" 2>/dev/null; then
    echo "✓ Kafka connector already installed: $CONTAINER_PATH"
    podman exec sql-gateway ls -lh "$CONTAINER_PATH"
    echo ""
    echo "If you're still getting errors, restart SQL Gateway:"
    echo "  podman restart sql-gateway"
    exit 0
fi

echo "Downloading Kafka connector..."
cd /tmp
if [ -f "$CONNECTOR_JAR" ]; then
    echo "Using existing file: /tmp/$CONNECTOR_JAR"
else
    echo "Downloading from: $MAVEN_URL"
    curl -L -o "$CONNECTOR_JAR" "$MAVEN_URL" || {
        echo "Error: Failed to download Kafka connector"
        exit 1
    }
fi

echo "Copying to SQL Gateway container..."
podman cp "/tmp/$CONNECTOR_JAR" "sql-gateway:$CONTAINER_PATH" || {
    echo "Error: Failed to copy connector to container"
    exit 1
}

echo "Verifying installation..."
if podman exec sql-gateway test -f "$CONTAINER_PATH" 2>/dev/null; then
    podman exec sql-gateway ls -lh "$CONTAINER_PATH"
    echo ""
    echo "✓ Kafka connector installed successfully!"
    echo ""
    echo "Restarting SQL Gateway to load the connector..."
    podman restart sql-gateway
    sleep 10
    
    if curl -s http://localhost:8083/info > /dev/null 2>&1; then
        echo "✓ SQL Gateway restarted and running"
        echo ""
        echo "You can now use Kafka connector in your queries!"
        echo "Example:"
        echo "  CREATE TABLE user_actions (...) WITH ('connector' = 'kafka', ...);"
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

