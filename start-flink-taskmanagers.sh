#!/bin/bash
# Start Flink Task Managers for job execution

set -e

NUM_TASKMANAGERS=${1:-1}

echo "=== Starting Flink Task Managers ==="
echo ""
echo "Number of Task Managers to start: $NUM_TASKMANAGERS"
echo ""

# Check if Job Manager is running
if ! curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "Error: Job Manager is not running"
    echo "Please start the Job Manager first:"
    echo "  podman run -d --name flink-jobmanager --network flink-network -p 8081:8081 flink:1.18.1-scala_2.12 jobmanager"
    exit 1
fi

echo "Job Manager is running ✓"
echo ""

# Stop existing Task Managers (optional)
echo "Stopping existing Task Managers..."
podman stop $(podman ps --format "{{.Names}}" | grep "flink-taskmanager") 2>/dev/null || true
podman rm $(podman ps -a --format "{{.Names}}" | grep "flink-taskmanager") 2>/dev/null || true

# Start Task Managers
for i in $(seq 1 $NUM_TASKMANAGERS); do
    echo "Starting Task Manager $i..."
    podman run -d \
      --name flink-taskmanager-$i \
      --network flink-network \
      flink:1.18.1-scala_2.12 \
      bash -c "sed -i 's/^jobmanager\.rpc\.address:.*/jobmanager.rpc.address: flink-jobmanager/' /opt/flink/conf/flink-conf.yaml && taskmanager"
    
    if [ $? -eq 0 ]; then
        echo "  ✓ Task Manager $i started"
    else
        echo "  ✗ Failed to start Task Manager $i"
        exit 1
    fi
done

echo ""
echo "Waiting for Task Managers to register (15 seconds)..."
sleep 15

echo ""
echo "=== Task Manager Status ==="
OVERVIEW=$(curl -s http://localhost:8081/overview)
TASKMANAGERS=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('taskmanagers', 0))")
SLOTS_TOTAL=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('slots-total', 0))")
SLOTS_AVAILABLE=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('slots-available', 0))")

echo "Task Managers registered: $TASKMANAGERS"
echo "Total slots: $SLOTS_TOTAL"
echo "Available slots: $SLOTS_AVAILABLE"
echo ""

if [ "$TASKMANAGERS" -gt 0 ]; then
    echo "✓ Task Managers are registered and ready!"
    echo ""
    echo "You can now run Flink jobs without NoResourceAvailableException."
else
    echo "⚠ Task Managers may still be registering..."
    echo "   Check again in a few seconds:"
    echo "   curl -s http://localhost:8081/overview | python3 -c \"import sys, json; d=json.load(sys.stdin); print(f'Task Managers: {d.get(\\\"taskmanagers\\\", 0)}')\""
fi

