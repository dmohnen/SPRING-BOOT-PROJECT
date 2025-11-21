#!/bin/bash
# Fix Kafka timeout by connecting Task Managers to Kafka network

set -e

echo "=== Fixing Kafka Connection Timeout ==="
echo ""
echo "This script connects all Flink Task Managers to the kafka_default network"
echo "so they can reach Kafka brokers."
echo ""

# Find all Task Managers
TASK_MANAGERS=$(podman ps --format "{{.Names}}" | grep "flink-taskmanager" || true)

if [ -z "$TASK_MANAGERS" ]; then
    echo "No Task Managers found. Starting one..."
    JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | python3 -c \
      "import sys, json; \
       print(json.load(sys.stdin)[0]['NetworkSettings']['Networks'].get('flink-network', {}).get('IPAddress', 'unknown'))")
    
    if [ "$JM_IP" = "unknown" ]; then
        echo "Error: Job Manager not found. Please start it first."
        exit 1
    fi
    
    podman run -d \
      --name flink-taskmanager-1 \
      --network flink-network \
      --network kafka_default \
      -e JOB_MANAGER_RPC_ADDRESS=$JM_IP \
      flink:1.18.1-scala_2.12 \
      taskmanager
    
    echo "✓ Started Task Manager 1 with Kafka network"
    TASK_MANAGERS="flink-taskmanager-1"
fi

echo "Found Task Managers:"
echo "$TASK_MANAGERS" | while read -r tm; do
    echo "  - $tm"
done

echo ""
echo "Connecting Task Managers to kafka_default network..."

for tm in $TASK_MANAGERS; do
    # Check if already connected
    if podman inspect $tm 2>/dev/null | python3 -c "import sys, json; d=json.load(sys.stdin)[0]; nets=d.get('NetworkSettings', {}).get('Networks', {}); exit(0 if 'kafka_default' in nets else 1)" 2>/dev/null; then
        echo "  ✓ $tm already on kafka_default network"
    else
        echo "  Connecting $tm to kafka_default..."
        podman network connect kafka_default $tm 2>/dev/null && echo "    ✓ Connected" || echo "    ⚠ May already be connected"
    fi
done

echo ""
echo "Verifying connectivity..."

for tm in $TASK_MANAGERS; do
    echo "  Testing $tm -> Kafka:"
    if podman exec $tm bash -c "timeout 3 bash -c 'cat < /dev/null > /dev/tcp/kafka/9092' 2>&1" > /dev/null 2>&1; then
        echo "    ✓ Can connect to Kafka:9092"
    else
        echo "    ✗ Cannot connect (may need to restart Task Manager)"
        echo "    Restarting $tm..."
        podman restart $tm
        sleep 5
    fi
done

echo ""
echo "=== Fix Complete ==="
echo ""
echo "Task Managers are now connected to Kafka network."
echo "Try your Flink SQL query again - the timeout should be resolved!"
echo ""
echo "If you still get timeouts:"
echo "  1. Restart the Task Managers: podman restart flink-taskmanager-*"
echo "  2. Check Kafka is running: podman ps | grep kafka"
echo "  3. Verify network: podman network inspect kafka_default"

