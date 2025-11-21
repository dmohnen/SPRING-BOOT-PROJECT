#!/bin/bash
# Install Kafka connector for Flink SQL Gateway
# Try multiple sources if Maven repo doesn't have the exact version

set -e

FLINK_VERSION="2.1.1"
# Connector uses format: connector-version-flink-version
# For Flink 2.0/2.1, use: 4.0.1-2.0
CONNECTOR_VERSION="4.0.1-2.0"
CONNECTOR_JAR="flink-sql-connector-kafka-${CONNECTOR_VERSION}.jar"

# Use Maven repo with correct version format
MAVEN_URL="https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/${CONNECTOR_VERSION}/${CONNECTOR_JAR}"

CONTAINER_PATH="/opt/flink/lib/${CONNECTOR_JAR}"

echo "=== Installing Kafka Connector for Flink ${FLINK_VERSION} ==="
echo ""

# Check if SQL Gateway container exists
if ! podman ps -a | grep -q sql-gateway; then
    echo "Error: SQL Gateway container 'sql-gateway' not found"
    echo "Start it first: ./start-sql-gateway-reliable.sh"
    exit 1
fi

# Check if already installed and valid
if podman exec sql-gateway test -f "$CONTAINER_PATH" 2>/dev/null; then
    SIZE=$(podman exec sql-gateway stat -c%s "$CONTAINER_PATH" 2>/dev/null || echo 0)
    if [ "$SIZE" -gt 1000000 ]; then
        echo "✓ Kafka connector already installed: $CONTAINER_PATH ($SIZE bytes)"
        podman exec sql-gateway ls -lh "$CONTAINER_PATH"
        echo ""
        echo "If you're still getting errors, restart SQL Gateway:"
        echo "  podman restart sql-gateway"
        exit 0
    else
        echo "⚠ Existing file too small ($SIZE bytes), reinstalling..."
        podman exec sql-gateway rm "$CONTAINER_PATH" 2>/dev/null || true
    fi
fi

echo "Downloading Kafka connector..."
cd /tmp
rm -f "$CONNECTOR_JAR"

# Try Apache downloads first
echo "Trying Apache downloads: $APACHE_URL"
curl -L -o "$CONNECTOR_JAR" "$APACHE_URL" 2>&1 | tail -3

if [ ! -f "$CONNECTOR_JAR" ] || [ $(stat -f%z "$CONNECTOR_JAR" 2>/dev/null || stat -c%s "$CONNECTOR_JAR" 2>/dev/null || echo 0) -lt 1000000 ]; then
    echo "Apache download failed, trying Maven repo..."
    rm -f "$CONNECTOR_JAR"
    curl -L -o "$CONNECTOR_JAR" "$MAVEN_URL" 2>&1 | tail -3
fi

# Verify download
if [ ! -f "$CONNECTOR_JAR" ]; then
    echo "Error: Failed to download Kafka connector"
    echo ""
    echo "Please download manually from:"
    echo "  $APACHE_URL"
    echo "  OR"
    echo "  $MAVEN_URL"
    echo ""
    echo "Then copy to container:"
    echo "  podman cp $CONNECTOR_JAR sql-gateway:/opt/flink/lib/"
    exit 1
fi

SIZE=$(stat -f%z "$CONNECTOR_JAR" 2>/dev/null || stat -c%s "$CONNECTOR_JAR" 2>/dev/null || echo 0)
if [ "$SIZE" -lt 1000000 ]; then
    echo "Error: Downloaded file too small ($SIZE bytes) - may not be valid JAR"
    echo "The Kafka connector for Flink ${FLINK_VERSION} may not be available yet."
    echo "Check: https://downloads.apache.org/flink/flink-${FLINK_VERSION}/"
    exit 1
fi

echo "✓ Downloaded: $SIZE bytes"
echo "Copying to SQL Gateway container..."
podman cp "$CONNECTOR_JAR" "sql-gateway:$CONTAINER_PATH" || {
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

