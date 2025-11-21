#!/bin/bash
# Install stable Flink 1.18 Kafka connector (avoids ClassCastException in 4.0.1-2.0)

set -e

echo "=== Installing Stable Flink 1.18 Kafka Connector ==="
echo ""

echo "1. Removing old connectors..."
podman exec sql-gateway rm -f /opt/flink/lib/flink-sql-connector-kafka-*.jar
podman exec sql-gateway rm -f /opt/flink/lib/flink-connector-kafka-*.jar
podman exec flink-jobmanager rm -f /opt/flink/lib/flink-sql-connector-kafka-*.jar
podman exec flink-jobmanager rm -f /opt/flink/lib/flink-connector-kafka-*.jar
echo "   ✓ Removed old connectors"

echo ""
echo "2. Downloading Flink 1.18 connector (3.0.2-1.18)..."
cd /tmp
rm -f flink-sql-connector-kafka-3.0.2-1.18.jar

curl -L -o flink-sql-connector-kafka-3.0.2-1.18.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar 2>&1 | tail -3

if [ ! -f flink-sql-connector-kafka-3.0.2-1.18.jar ]; then
    echo "Error: Failed to download connector"
    exit 1
fi

SIZE=$(stat -f%z flink-sql-connector-kafka-3.0.2-1.18.jar 2>/dev/null || stat -c%s flink-sql-connector-kafka-3.0.2-1.18.jar 2>/dev/null || echo 0)
if [ "$SIZE" -lt 1000000 ]; then
    echo "Error: Downloaded file too small ($SIZE bytes)"
    exit 1
fi

echo "   ✓ Downloaded: $SIZE bytes"

echo ""
echo "3. Installing to containers..."
podman cp flink-sql-connector-kafka-3.0.2-1.18.jar sql-gateway:/opt/flink/lib/
podman cp flink-sql-connector-kafka-3.0.2-1.18.jar flink-jobmanager:/opt/flink/lib/
echo "   ✓ Installed"

echo ""
echo "4. Verifying installation..."
echo "SQL Gateway:"
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka
echo ""
echo "Job Manager:"
podman exec flink-jobmanager ls -lh /opt/flink/lib/ | grep -i kafka

echo ""
echo "5. Restarting components..."
podman restart sql-gateway
podman restart flink-jobmanager
echo "   Waiting for components to start (10 seconds)..."
sleep 10

if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "   ✓ SQL Gateway is accessible"
else
    echo "   ⚠ SQL Gateway may not be ready yet"
fi

if curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "   ✓ Job Manager is accessible"
else
    echo "   ⚠ Job Manager may not be ready yet"
fi

echo ""
echo "=== Done ==="
echo ""
echo "Installed: flink-sql-connector-kafka-3.0.2-1.18.jar"
echo "This is the stable Flink 1.18 connector that should work with Flink 2.1.1"
echo "and avoid the ClassCastException issue in version 4.0.1-2.0."
echo ""
echo "Try your query again - the ClassCastException should be resolved!"

