#!/bin/bash
# Fix SQL Gateway config for interactive mode

set -e

JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | \
    python3 -c "import sys, json; \
    print(json.load(sys.stdin)[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

if [ -z "$JM_IP" ]; then
    echo "Error: Could not get Job Manager IP"
    echo "Make sure flink-jobmanager is running: podman ps | grep jobmanager"
    exit 1
fi

echo "=== Fixing SQL Gateway for Interactive Mode ==="
echo ""
echo "Job Manager IP: $JM_IP"
echo ""

echo "Updating SQL Gateway config..."
podman exec sql-gateway bash -c \
  "sed -i 's/^rest.address:.*/rest.address: $JM_IP/' /opt/flink/conf/flink-conf.yaml 2>/dev/null && \
   sed -i 's/^jobmanager.rpc.address:.*/jobmanager.rpc.address: flink-jobmanager/' /opt/flink/conf/flink-conf.yaml 2>/dev/null && \
   echo 'Config updated:' && \
   grep -E 'rest.address|jobmanager.rpc.address' /opt/flink/conf/flink-conf.yaml 2>/dev/null | head -2" || echo "Config update (file may not exist in this Flink version)"

echo ""
echo "Restarting SQL Gateway..."
podman restart sql-gateway
echo "Waiting for SQL Gateway to start (10 seconds)..."
sleep 10

echo ""
echo "Testing SQL Gateway..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ SQL Gateway is running"
    
    echo ""
    echo "Testing gateway mode connection..."
    TEST_OUTPUT=$(podman exec sql-gateway timeout 5 bash -c \
      'echo "SELECT '\''test'\'';" | /opt/flink/bin/sql-client.sh gateway -e localhost:8083 2>&1' | head -10)
    
    if echo "$TEST_OUTPUT" | grep -qi "connection refused\|0.0.0.0:8081"; then
        echo "⚠ Still seeing connection errors (may be from startup retries)"
    else
        echo "✓ Gateway mode connection appears to be working"
    fi
    
    echo ""
    echo "=== Done ==="
    echo ""
    echo "Now try interactive mode:"
    echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083"
    echo ""
    echo "If you still get connection refused, check logs:"
    echo "  podman logs sql-gateway --tail 50 | grep -i 'connection refused\|0.0.0.0:8081'"
else
    echo "✗ SQL Gateway is not responding"
    echo "Check logs: podman logs sql-gateway"
    exit 1
fi

