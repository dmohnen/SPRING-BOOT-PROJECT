#!/bin/bash
# Start Flink Task Manager with correct configuration

set -e

NUM_TASKMANAGERS=${1:-1}

echo "=== Starting Flink Task Managers ==="
echo ""

# Check if Job Manager is running
if ! curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "Error: Job Manager is not running"
    echo "Please start the Job Manager first"
    exit 1
fi

echo "Job Manager is running ✓"
echo ""

# Get Job Manager hostname (should be flink-jobmanager)
JM_HOSTNAME=$(podman exec flink-jobmanager hostname 2>/dev/null || echo "flink-jobmanager")
echo "Job Manager hostname: $JM_HOSTNAME"
echo ""

# Stop existing Task Managers
echo "Stopping existing Task Managers..."
podman stop $(podman ps -a --format "{{.Names}}" | grep "flink-taskmanager") 2>/dev/null || true
podman rm $(podman ps -a --format "{{.Names}}" | grep "flink-taskmanager") 2>/dev/null || true

# Start Task Managers
echo "Starting $NUM_TASKMANAGERS Task Manager(s)..."
for i in $(seq 1 $NUM_TASKMANAGERS); do
    echo "  Starting Task Manager $i..."
    podman run -d \
      --name flink-taskmanager-$i \
      --network flink-network \
      --network kafka_default \
      -e JOB_MANAGER_RPC_ADDRESS=$JM_HOSTNAME \
      flink:1.18.1-scala_2.12 \
      taskmanager
    
    if [ $? -eq 0 ]; then
        echo "    ✓ Started"
    else
        echo "    ✗ Failed to start"
        exit 1
    fi
done

echo ""
echo "Waiting for Task Managers to register (25 seconds)..."
sleep 25

echo ""
echo "=== Status ==="
OVERVIEW=$(curl -s http://localhost:8081/overview)
TASKMANAGERS=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('taskmanagers', 0))")
SLOTS_TOTAL=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('slots-total', 0))")
SLOTS_AVAILABLE=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('slots-available', 0))")

echo "Task Managers registered: $TASKMANAGERS"
echo "Total slots: $SLOTS_TOTAL"
echo "Available slots: $SLOTS_AVAILABLE"
echo ""

if [ "$TASKMANAGERS" -gt 0 ]; then
    echo "✓✓✓ SUCCESS! Task Managers are registered!"
    echo ""
    echo "You can now run Flink jobs!"
else
    echo "⚠ Task Managers may still be registering..."
    echo "   Check again in a few seconds"
fi

