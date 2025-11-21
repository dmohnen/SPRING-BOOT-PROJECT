#!/bin/bash
# Fix for JobSubmissionException

echo "=== Fixing Flink JobSubmissionException ==="
echo ""

echo "1. Ensuring Kafka connector is on all containers..."
CONNECTOR_JAR="flink-sql-connector-kafka-1.17.2.jar"

# Check if connector exists locally
if [ ! -f "/tmp/$CONNECTOR_JAR" ]; then
    echo "   Downloading Kafka connector..."
    cd /tmp
    wget -q https://repo.maven.apache.org/maven2/org/apache/flink/flink-sql-connector-kafka/1.17.2/$CONNECTOR_JAR || {
        echo "   ERROR: Could not download connector"
        exit 1
    }
fi

# Copy to all containers
for container in sql-gateway flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3; do
    if ! podman exec $container ls /opt/flink/lib/ 2>/dev/null | grep -q kafka; then
        echo "   Copying to $container..."
        podman cp /tmp/$CONNECTOR_JAR $container:/opt/flink/lib/
    fi
done

echo ""
echo "2. Restarting Flink cluster..."
podman restart flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3 sql-gateway

echo ""
echo "3. Waiting for cluster to be ready (15 seconds)..."
sleep 15

echo ""
echo "4. Verifying cluster status..."
TM_COUNT=$(curl -s http://localhost:8081/taskmanagers 2>/dev/null | python3 -c "import sys, json; print(len(json.load(sys.stdin).get('taskmanagers', [])))" 2>/dev/null || echo "0")
echo "   Task managers: $TM_COUNT/3"

if [ "$TM_COUNT" -eq 3 ]; then
    echo "   ✓ Cluster is ready"
else
    echo "   ⚠ Waiting for task managers to register..."
    sleep 10
fi

echo ""
echo "5. Testing with minimal CREATE TABLE..."
echo ""
echo "Try this simplified version:"
echo ""
cat << 'EOF'
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json'
);
EOF

echo ""
echo "=== Done ==="
echo "If still getting errors, check:"
echo "  - podman logs flink-jobmanager | tail -50"
echo "  - podman logs sql-gateway | tail -50"
echo "  - Ensure all containers can reach Kafka"

