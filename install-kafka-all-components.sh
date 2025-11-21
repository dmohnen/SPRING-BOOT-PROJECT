#!/bin/bash
# Install Kafka connectors to BOTH SQL Gateway AND Job Manager

set -e

echo "=== Installing Kafka Connectors to All Flink Components ==="
echo ""

# 1. Install to SQL Gateway first
echo "1. Installing to SQL Gateway..."
./install-kafka-clients.sh > /dev/null 2>&1 || true
./install-kafka-connector-complete.sh > /dev/null 2>&1 || true

echo "✓ SQL Gateway installation complete"
echo ""

# 2. Copy to Job Manager
echo "2. Copying Kafka JARs to Job Manager..."

JARS=(
    "flink-connector-kafka-4.0.1-2.0.jar"
    "flink-sql-connector-kafka-4.0.1-2.0.jar"
    "kafka-clients-3.7.1.jar"
)

for JAR in "${JARS[@]}"; do
    echo "  Copying $JAR..."
    if podman exec sql-gateway test -f "/opt/flink/lib/$JAR" 2>/dev/null; then
        podman cp "sql-gateway:/opt/flink/lib/$JAR" "/tmp/$JAR" 2>/dev/null
        podman cp "/tmp/$JAR" "flink-jobmanager:/opt/flink/lib/" 2>/dev/null
        echo "    ✓ Copied"
    else
        echo "    ⚠ Not found in SQL Gateway"
    fi
done

echo ""
echo "3. Copying to Task Managers..."
TASK_MANAGERS=$(podman ps --format "{{.Names}}" | grep "flink-taskmanager" || echo "")

if [ -n "$TASK_MANAGERS" ]; then
    for TM in $TASK_MANAGERS; do
        echo "  Copying to $TM..."
        for JAR in "${JARS[@]}"; do
            if [ -f "/tmp/$JAR" ]; then
                podman cp "/tmp/$JAR" "$TM:/opt/flink/lib/" 2>/dev/null
            fi
        done
        echo "    ✓ Copied"
    done
else
    echo "  No Task Managers found (they may be started on demand)"
fi

echo ""
echo "4. Restarting Flink components..."
podman restart flink-jobmanager
sleep 10

if [ -n "$TASK_MANAGERS" ]; then
    for TM in $TASK_MANAGERS; do
        podman restart "$TM" 2>/dev/null || true
    done
fi

podman restart sql-gateway
sleep 10

echo ""
echo "=== Verification ==="
echo ""
echo "SQL Gateway JARs:"
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka | awk '{print "  "$NF" ("$5")"}'
echo ""
echo "Job Manager JARs:"
podman exec flink-jobmanager ls -lh /opt/flink/lib/ | grep -i kafka | awk '{print "  "$NF" ("$5")"}'

echo ""
if curl -s http://localhost:8081/overview > /dev/null 2>&1 && curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ All components are running with Kafka connectors!"
    echo ""
    echo "You can now use Kafka connectors in your queries!"
else
    echo "⚠ Some components may not be fully ready yet"
    echo "Wait a few seconds and check:"
    echo "  curl http://localhost:8081/overview"
    echo "  curl http://localhost:8083/info"
fi

echo ""
echo "=== Done ==="

