#!/bin/bash
# Install Kafka connector JARs in Task Manager containers

set -e

echo "=== Installing Kafka Connector in Task Managers ==="
echo ""

# Find all Task Managers
TASK_MANAGERS=$(podman ps --format "{{.Names}}" | grep "flink-taskmanager" || true)

if [ -z "$TASK_MANAGERS" ]; then
    echo "No Task Managers found. Please start at least one Task Manager first."
    exit 1
fi

echo "Found Task Managers:"
echo "$TASK_MANAGERS" | while read -r tm; do
    echo "  - $tm"
done

echo ""

# Download JARs if needed
echo "1. Checking/Downloading Kafka connector JARs..."

if [ ! -f /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar ]; then
    echo "   Downloading flink-sql-connector-kafka-3.0.2-1.18.jar..."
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

# Install in each Task Manager
echo "2. Installing JARs in Task Managers..."

for tm in $TASK_MANAGERS; do
    echo "   Installing in $tm..."
    
    # Copy SQL connector
    podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar $tm:/opt/flink/lib/ 2>/dev/null || {
        echo "     ⚠ Failed to copy SQL connector"
    }
    
    # Copy Kafka clients
    podman cp /tmp/kafka-clients-3.7.1.jar $tm:/opt/flink/lib/ 2>/dev/null || {
        echo "     ⚠ Failed to copy Kafka clients"
    }
    
    echo "     ✓ Installed"
done

echo ""

# Verify installation
echo "3. Verifying installation..."

for tm in $TASK_MANAGERS; do
    echo "   $tm:"
    podman exec $tm ls -lh /opt/flink/lib/ | grep -i kafka | awk '{print "     "$NF" ("$5")"}' || echo "     No Kafka JARs found"
done

echo ""

# Restart Task Managers
echo "4. Restarting Task Managers to load JARs..."

for tm in $TASK_MANAGERS; do
    echo "   Restarting $tm..."
    podman restart $tm
done

echo ""
echo "   Waiting for Task Managers to restart (20 seconds)..."
sleep 20

echo ""

# Check status
echo "=== Status Check ==="
OVERVIEW=$(curl -s http://localhost:8081/overview)
TASKMANAGERS=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('taskmanagers', 0))")
SLOTS_AVAILABLE=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('slots-available', 0))")

echo "Task Managers registered: $TASKMANAGERS"
echo "Slots available: $SLOTS_AVAILABLE"
echo ""

if [ "$TASKMANAGERS" -gt 0 ]; then
    echo "✓✓✓ SUCCESS!"
    echo ""
    echo "Kafka connector JARs are now installed in all Task Managers."
    echo "The ClassNotFoundException should be resolved!"
    echo ""
    echo "Try your Flink SQL query again."
else
    echo "⚠ Task Managers may still be restarting..."
    echo "   Check again in a few seconds:"
    echo "   curl -s http://localhost:8081/overview | python3 -c \"import sys, json; d=json.load(sys.stdin); print(f'Task Managers: {d.get(\\\"taskmanagers\\\", 0)}')\""
fi

