#!/bin/bash
# Test Flink cluster connectivity and diagnose JobSubmissionException

echo "=== Flink Cluster Diagnostics ==="
echo ""

echo "1. Checking container status..."
podman ps | grep flink
echo ""

echo "2. Checking Kafka connector on all containers..."
for container in sql-gateway flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3; do
    if podman exec $container ls /opt/flink/lib/ 2>/dev/null | grep -q kafka; then
        echo "   ✓ $container: Kafka connector found"
    else
        echo "   ✗ $container: Kafka connector MISSING"
    fi
done
echo ""

echo "3. Checking task manager registration..."
TM_COUNT=$(curl -s http://localhost:8081/taskmanagers 2>/dev/null | python3 -c "import sys, json; data=json.load(sys.stdin); print(len(data.get('taskmanagers', [])))" 2>/dev/null || echo "0")
echo "   Registered task managers: $TM_COUNT"
if [ "$TM_COUNT" -lt 3 ]; then
    echo "   ⚠ WARNING: Expected 3 task managers, found $TM_COUNT"
fi
echo ""

echo "4. Checking available slots..."
curl -s http://localhost:8081/taskmanagers 2>/dev/null | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    total_slots = sum(tm.get('slotsNumber', 0) for tm in data.get('taskmanagers', []))
    free_slots = sum(tm.get('freeSlots', 0) for tm in data.get('taskmanagers', []))
    print(f'   Total slots: {total_slots}')
    print(f'   Free slots: {free_slots}')
except:
    print('   Could not parse task manager data')
" 2>/dev/null
echo ""

echo "5. Checking Job Manager connectivity..."
if curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "   ✓ Job Manager is accessible"
else
    echo "   ✗ Job Manager is NOT accessible"
fi
echo ""

echo "6. Recent errors from SQL Gateway..."
podman logs sql-gateway --tail 50 2>&1 | grep -i -E "error|exception|failed" | tail -5
echo ""

echo "7. Recent errors from Job Manager..."
podman logs flink-jobmanager --tail 50 2>&1 | grep -i -E "error|exception|failed" | tail -5
echo ""

echo "=== Recommendations ==="
if [ "$TM_COUNT" -lt 3 ]; then
    echo "- Restart task managers: podman restart flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3"
fi
echo "- Check network connectivity between containers"
echo "- Verify all containers can reach Kafka"
echo "- Check Flink logs for specific error messages"

