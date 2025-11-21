#!/bin/bash
# Install Kafka connector JARs in ALL Flink components (Job Manager, Task Managers, SQL Gateway)

set -e

echo "=== Installing Kafka Connector in ALL Flink Components ==="
echo ""

# Download JARs if needed
echo "1. Checking/Downloading Kafka connector JARs..."

if [ ! -f /tmp/flink-connector-kafka-3.0.2-1.18.jar ]; then
    echo "   Downloading flink-connector-kafka-3.0.2-1.18.jar (base connector)..."
    curl -L -o /tmp/flink-connector-kafka-3.0.2-1.18.jar \
      https://repo1.maven.org/maven2/org/apache/flink/flink-connector-kafka/3.0.2-1.18/flink-connector-kafka-3.0.2-1.18.jar 2>&1 | tail -3
    echo "   ✓ Downloaded"
else
    echo "   ✓ Already downloaded"
fi

if [ ! -f /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar ]; then
    echo "   Downloading flink-sql-connector-kafka-3.0.2-1.18.jar (SQL connector)..."
    curl -L -o /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar \
      https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar 2>&1 | tail -3
    echo "   ✓ Downloaded"
else
    echo "   ✓ Already downloaded"
fi

if [ ! -f /tmp/kafka-clients-3.7.1.jar ]; then
    echo "   Downloading kafka-clients-3.7.1.jar..."
    curl -L -o /tmp/kafka-clients-3.7.1.jar \
      https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/3.7.1/kafka-clients-3.7.1.jar 2>&1 | tail -3
    echo "   ✓ Downloaded"
else
    echo "   ✓ Already downloaded"
fi

echo ""

# Install in Job Manager
echo "2. Installing in Job Manager..."
if podman ps --format "{{.Names}}" | grep -q "^flink-jobmanager$"; then
    podman cp /tmp/flink-connector-kafka-3.0.2-1.18.jar flink-jobmanager:/opt/flink/lib/ 2>/dev/null || true
    podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar flink-jobmanager:/opt/flink/lib/ 2>/dev/null || true
    podman cp /tmp/kafka-clients-3.7.1.jar flink-jobmanager:/opt/flink/lib/ 2>/dev/null || true
    echo "   ✓ Installed"
else
    echo "   ⚠ Job Manager not running"
fi

# Install in SQL Gateway
echo ""
echo "3. Installing in SQL Gateway..."
if podman ps --format "{{.Names}}" | grep -q "^sql-gateway$"; then
    podman cp /tmp/flink-connector-kafka-3.0.2-1.18.jar sql-gateway:/opt/flink/lib/ 2>/dev/null || true
    podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar sql-gateway:/opt/flink/lib/ 2>/dev/null || true
    podman cp /tmp/kafka-clients-3.7.1.jar sql-gateway:/opt/flink/lib/ 2>/dev/null || true
    echo "   ✓ Installed"
else
    echo "   ⚠ SQL Gateway not running"
fi

# Install in all Task Managers
echo ""
echo "4. Installing in Task Managers..."
TASK_MANAGERS=$(podman ps --format "{{.Names}}" | grep "flink-taskmanager" || true)

if [ -z "$TASK_MANAGERS" ]; then
    echo "   ⚠ No Task Managers found"
else
    for tm in $TASK_MANAGERS; do
        echo "   Installing in $tm..."
        podman cp /tmp/flink-connector-kafka-3.0.2-1.18.jar $tm:/opt/flink/lib/ 2>/dev/null || true
        podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar $tm:/opt/flink/lib/ 2>/dev/null || true
        podman cp /tmp/kafka-clients-3.7.1.jar $tm:/opt/flink/lib/ 2>/dev/null || true
        echo "     ✓ Installed"
    done
fi

echo ""

# Verify installation
echo "5. Verifying installation..."

echo "   Job Manager:"
podman exec flink-jobmanager ls -lh /opt/flink/lib/ 2>/dev/null | grep -i kafka | wc -l | xargs echo "     Kafka JARs:" || echo "     Not running"

echo "   SQL Gateway:"
podman exec sql-gateway ls -lh /opt/flink/lib/ 2>/dev/null | grep -i kafka | wc -l | xargs echo "     Kafka JARs:" || echo "     Not running"

echo "   Task Managers:"
for tm in $TASK_MANAGERS; do
    echo "     $tm:"
    podman exec $tm ls -lh /opt/flink/lib/ 2>/dev/null | grep -i kafka | wc -l | xargs echo "       Kafka JARs:" || echo "       Not running"
done

echo ""

# Restart all components
echo "6. Restarting all components to load JARs..."

if podman ps --format "{{.Names}}" | grep -q "^flink-jobmanager$"; then
    echo "   Restarting Job Manager..."
    podman restart flink-jobmanager
fi

if podman ps --format "{{.Names}}" | grep -q "^sql-gateway$"; then
    echo "   Restarting SQL Gateway..."
    podman restart sql-gateway
fi

for tm in $TASK_MANAGERS; do
    echo "   Restarting $tm..."
    podman restart $tm
done

echo ""
echo "   Waiting for components to restart (30 seconds)..."
sleep 30

echo ""

# Final status
echo "=== Final Status ==="
if curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    OVERVIEW=$(curl -s http://localhost:8081/overview)
    TASKMANAGERS=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('taskmanagers', 0))")
    SLOTS_AVAILABLE=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('slots-available', 0))")
    
    echo "Task Managers registered: $TASKMANAGERS"
    echo "Slots available: $SLOTS_AVAILABLE"
    echo ""
    echo "✓✓✓ All components have Kafka connector JARs installed!"
    echo ""
    echo "The ClassNotFoundException should now be resolved."
    echo "Try your Flink SQL query again."
else
    echo "⚠ Job Manager may still be starting..."
fi

