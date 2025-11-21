#!/bin/bash
# Start the complete Flink cluster

echo "=== Starting Flink Cluster ==="
echo ""

echo "1. Starting Job Manager..."
if podman ps -a | grep -q flink-jobmanager; then
    podman start flink-jobmanager
else
    echo "   ✗ Job Manager container not found!"
    echo "   You need to create it first"
    exit 1
fi

echo ""
echo "2. Waiting for Job Manager to start (10 seconds)..."
sleep 10

echo ""
echo "3. Checking Job Manager status..."
if curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "   ✓ Job Manager is running on http://localhost:8081"
else
    echo "   ✗ Job Manager is not responding"
    echo "   Check logs: podman logs flink-jobmanager"
fi

echo ""
echo "4. Starting Task Managers..."
for tm in flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3; do
    if podman ps -a | grep -q $tm; then
        podman start $tm 2>/dev/null && echo "   ✓ Started $tm" || echo "   ✗ Failed to start $tm"
    fi
done

echo ""
echo "5. Waiting for Task Managers to register (10 seconds)..."
sleep 10

echo ""
echo "6. Checking cluster status..."
TM_COUNT=$(curl -s http://localhost:8081/taskmanagers 2>/dev/null | python3 -c "import sys, json; print(len(json.load(sys.stdin).get('taskmanagers', [])))" 2>/dev/null || echo "0")
echo "   Registered Task Managers: $TM_COUNT/3"

echo ""
echo "7. Checking SQL Gateway..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "   ✓ SQL Gateway is running on http://localhost:8083"
else
    echo "   ✗ SQL Gateway is not running"
    echo "   Start it: ./start-sql-gateway.sh"
fi

echo ""
echo "=== Done ==="
echo ""
echo "Cluster status:"
echo "  Job Manager: http://localhost:8081"
echo "  SQL Gateway: http://localhost:8083"
echo "  Task Managers: $TM_COUNT/3"
echo ""
echo "Test with:"
echo "  ./use-flink-rest-api.sh \"SELECT 'hello world';\""

