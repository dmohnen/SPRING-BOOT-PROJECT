#!/bin/bash
# Fix Kafka partition with no leader (causes describeTopics timeout)

set -e

echo "=== Fixing Kafka Partition Leader Issue ==="
echo ""
echo "Problem: Topic partition has no leader, causing describeTopics to timeout"
echo ""

# Check Kafka status
KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep kafka | head -1)

if [ -z "$KAFKA_CONTAINER" ]; then
    echo "Error: Kafka container not found"
    exit 1
fi

echo "1. Checking current partition state..."
podman exec $KAFKA_CONTAINER kafka-topics --bootstrap-server localhost:9092 --describe --topic user-actions 2>&1 | grep -E "Leader|Partition"

echo ""
echo "2. Checking Zookeeper connection..."
if podman ps | grep -q zookeeper; then
    echo "   ✓ Zookeeper is running"
    ZK_CONNECT=$(podman exec $KAFKA_CONTAINER env | grep KAFKA_ZOOKEEPER_CONNECT | cut -d'=' -f2 || echo "zookeeper:2181")
    echo "   Zookeeper: $ZK_CONNECT"
    
    # Test Zookeeper connection
    if podman exec $KAFKA_CONTAINER bash -c "timeout 3 bash -c 'cat < /dev/null > /dev/tcp/zookeeper/2181' 2>&1" > /dev/null 2>&1; then
        echo "   ✓ Can connect to Zookeeper"
    else
        echo "   ✗ Cannot connect to Zookeeper"
        echo "   This may be the root cause!"
    fi
else
    echo "   ✗ Zookeeper is NOT running!"
    echo "   Kafka requires Zookeeper for leader election"
    exit 1
fi

echo ""
echo "3. Checking Kafka controller..."
CONTROLLER_LOG=$(podman logs $KAFKA_CONTAINER --tail 100 | grep -i "controller" | tail -3)
if [ -n "$CONTROLLER_LOG" ]; then
    echo "   Recent controller activity:"
    echo "$CONTROLLER_LOG" | sed 's/^/     /'
else
    echo "   ⚠ No recent controller activity"
fi

echo ""
echo "4. Attempting to fix by restarting Kafka..."
echo "   This will trigger a new leader election"
echo ""

# Get Kafka configuration
KAFKA_IMAGE=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; print(json.load(sys.stdin)[0].get('Config', {}).get('Image', ''))")

NETWORKS=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   print(' '.join([f\"--network {k}\" for k in nets.keys()]))" 2>/dev/null)

# Get environment variables
KAFKA_ENV=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   env=d.get('Config', {}).get('Env', []); \
   print(' '.join([f\"-e {e}\" for e in env]))")

echo "Stopping Kafka..."
podman stop $KAFKA_CONTAINER
podman rm $KAFKA_CONTAINER

echo ""
echo "Starting Kafka (this will trigger leader election)..."
podman run -d \
  --name kafka \
  $NETWORKS \
  $KAFKA_ENV \
  $KAFKA_IMAGE

echo "✓ Kafka restarted"
echo ""
echo "Waiting for Kafka to start and elect leaders (30 seconds)..."
sleep 30

echo ""
echo "5. Verifying partition leader..."
LEADER=$(podman exec kafka kafka-topics --bootstrap-server localhost:9092 --describe --topic user-actions 2>&1 | grep "Partition: 0" | awk '{print $8}')

if [ "$LEADER" = "none" ] || [ -z "$LEADER" ]; then
    echo "   ✗ Still no leader!"
    echo ""
    echo "   Trying alternative fix: Delete and recreate topic..."
    echo ""
    
    # Delete topic
    podman exec kafka kafka-topics --bootstrap-server localhost:9092 --delete --topic user-actions 2>&1 || true
    sleep 5
    
    # Recreate topic
    podman exec kafka kafka-topics --bootstrap-server localhost:9092 --create \
      --topic user-actions \
      --partitions 1 \
      --replication-factor 1 2>&1
    
    echo "   ✓ Topic recreated"
    sleep 5
    
    # Check again
    LEADER=$(podman exec kafka kafka-topics --bootstrap-server localhost:9092 --describe --topic user-actions 2>&1 | grep "Partition: 0" | awk '{print $8}')
fi

echo ""
echo "=== Result ==="
if [ "$LEADER" != "none" ] && [ -n "$LEADER" ]; then
    echo "✓ SUCCESS! Partition now has leader: $LEADER"
    echo ""
    echo "describeTopics should now work!"
else
    echo "✗ Still no leader. Check Zookeeper and Kafka logs:"
    echo "  podman logs kafka --tail 50"
    echo "  podman logs zookeeper --tail 50"
fi

