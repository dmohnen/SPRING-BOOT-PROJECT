#!/bin/bash
# Configure Task Managers to have more slots per manager

set -e

NUM_SLOTS=${1:-4}

echo "=== Configuring Task Manager Slots ==="
echo ""
echo "Setting each Task Manager to have $NUM_SLOTS slots"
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

# Update each Task Manager
echo "Updating Task Manager configurations..."

for tm in $TASK_MANAGERS; do
    echo "  Configuring $tm..."
    
    # Update flink-conf.yaml
    podman exec $tm bash -c "
      # Remove old entry if exists
      sed -i '/^taskmanager\.numberOfTaskSlots:/d' /opt/flink/conf/flink-conf.yaml 2>/dev/null || true
      
      # Add new entry
      echo 'taskmanager.numberOfTaskSlots: $NUM_SLOTS' >> /opt/flink/conf/flink-conf.yaml
    "
    
    echo "    ✓ Updated config"
done

echo ""

# Restart all Task Managers
echo "Restarting Task Managers to apply new slot configuration..."

for tm in $TASK_MANAGERS; do
    echo "  Restarting $tm..."
    podman restart $tm
done

echo ""
echo "Waiting for Task Managers to restart and register (30 seconds)..."
sleep 30

echo ""

# Check status
echo "=== Status Check ==="
OVERVIEW=$(curl -s http://localhost:8081/overview)
TASKMANAGERS=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('taskmanagers', 0))")
SLOTS_TOTAL=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('slots-total', 0))")
SLOTS_AVAILABLE=$(echo "$OVERVIEW" | python3 -c "import sys, json; print(json.load(sys.stdin).get('slots-available', 0))")

echo "Task Managers: $TASKMANAGERS"
echo "Total slots: $SLOTS_TOTAL (expected: $((TASKMANAGERS * NUM_SLOTS)))"
echo "Available slots: $SLOTS_AVAILABLE"
echo ""

if [ "$SLOTS_TOTAL" -eq $((TASKMANAGERS * NUM_SLOTS)) ]; then
    echo "✓✓✓ SUCCESS! Task Managers now have $NUM_SLOTS slots each!"
    echo ""
    echo "You now have $SLOTS_TOTAL total slots available for parallel processing."
else
    echo "⚠ Slots may still be registering..."
    echo "   Expected: $((TASKMANAGERS * NUM_SLOTS)) slots"
    echo "   Current: $SLOTS_TOTAL slots"
    echo "   Check again in a few seconds"
fi

