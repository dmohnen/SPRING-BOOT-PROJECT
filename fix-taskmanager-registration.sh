#!/bin/bash
# Fix Task Manager registration by ensuring Job Manager and Task Manager RPC addresses match

set -e

echo "=== Fixing Task Manager Registration ==="
echo ""

# Get Job Manager IP
JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | python3 -c \
  "import sys, json; \
   print(json.load(sys.stdin)[0]['NetworkSettings']['Networks'].get('flink-network', {}).get('IPAddress', 'unknown'))")

if [ "$JM_IP" = "unknown" ]; then
    echo "Error: Job Manager not found or not on flink-network"
    exit 1
fi

echo "Job Manager IP: $JM_IP"
echo ""

# Update Job Manager config
echo "1. Updating Job Manager RPC address..."
podman exec flink-jobmanager bash -c "sed -i 's/^jobmanager\.rpc\.address:.*/jobmanager.rpc.address: $JM_IP/' /opt/flink/conf/flink-conf.yaml"
echo "   ✓ Updated"

# Verify Job Manager config
echo ""
echo "   Job Manager config:"
podman exec flink-jobmanager grep "jobmanager.rpc.address" /opt/flink/conf/flink-conf.yaml

# Find all Task Managers
TASK_MANAGERS=$(podman ps --format "{{.Names}}" | grep "flink-taskmanager" || true)

if [ -z "$TASK_MANAGERS" ]; then
    echo ""
    echo "No Task Managers found. Starting one..."
    podman run -d \
      --name flink-taskmanager-1 \
      --network flink-network \
      --network kafka_default \
      -e JOB_MANAGER_RPC_ADDRESS=$JM_IP \
      flink:1.18.1-scala_2.12 \
      taskmanager
    
    echo "   ✓ Started Task Manager 1"
    TASK_MANAGERS="flink-taskmanager-1"
    sleep 20
else
    # Update each Task Manager
    echo ""
    echo "2. Updating Task Manager RPC addresses..."
    for tm in $TASK_MANAGERS; do
        echo "   Updating $tm..."
        podman exec $tm bash -c "sed -i 's/^jobmanager\.rpc\.address:.*/jobmanager.rpc.address: $JM_IP/' /opt/flink/conf/flink-conf.yaml 2>/dev/null || true"
        
        # Also set environment variable (takes precedence)
        podman stop $tm 2>/dev/null || true
        podman rm $tm 2>/dev/null || true
        
        podman run -d \
          --name $tm \
          --network flink-network \
          --network kafka_default \
          -e JOB_MANAGER_RPC_ADDRESS=$JM_IP \
          flink:1.18.1-scala_2.12 \
          taskmanager
        
        echo "     ✓ Restarted $tm"
    done
    
    echo ""
    echo "   Waiting for Task Managers to register (20 seconds)..."
    sleep 20
fi

# Restart Job Manager to apply config
echo ""
echo "3. Restarting Job Manager..."
podman restart flink-jobmanager
echo "   Waiting for Job Manager to start (15 seconds)..."
sleep 15

# Check status
echo ""
echo "=== Status Check ==="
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
    echo "NoResourceAvailableException is FIXED!"
    echo "You can now run your Flink jobs!"
else
    echo "⚠ Task Managers may still be registering..."
    echo ""
    echo "Check Task Manager logs:"
    for tm in $TASK_MANAGERS; do
        echo "  podman logs $tm --tail 10"
    done
fi

