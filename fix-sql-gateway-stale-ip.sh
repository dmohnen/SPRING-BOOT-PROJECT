#!/bin/bash
# Fix SQL Gateway stale IP issue by using hostname instead of IP

set -e

echo "=== Fixing SQL Gateway Stale IP Issue ==="
echo ""

# Get current Job Manager IP
JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | python3 -c \
  "import sys, json; \
   print(json.load(sys.stdin)[0]['NetworkSettings']['Networks'].get('flink-network', {}).get('IPAddress', 'flink-jobmanager'))")

echo "Current Job Manager IP: $JM_IP"
echo ""

# Check current config
echo "Current config.yaml:"
podman exec sql-gateway cat /opt/flink/conf/config.yaml 2>/dev/null || {
    echo "Error: SQL Gateway container not running"
    exit 1
}

echo ""
echo "Updating config.yaml to use hostname 'flink-jobmanager'..."
podman exec sql-gateway sed -i 's/address: [0-9]\+\.[0-9]\+\.[0-9]\+\.[0-9]\+/address: flink-jobmanager/' /opt/flink/conf/config.yaml

echo "✓ Updated"
echo ""

echo "New config.yaml:"
podman exec sql-gateway cat /opt/flink/conf/config.yaml

echo ""
echo "Restarting SQL Gateway..."
podman restart sql-gateway

echo "Waiting for SQL Gateway to restart (10 seconds)..."
sleep 10

echo ""
echo "Verifying connection..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ SQL Gateway is accessible"
else
    echo "⚠ SQL Gateway may not be ready yet"
fi

echo ""
echo "Checking for connection errors..."
podman logs sql-gateway --tail 20 2>&1 | grep -i "error\|exception\|refused" | tail -5 || echo "No connection errors found"

echo ""
echo "=== Fix Complete ==="
echo ""
echo "The SQL Gateway should now connect to the Job Manager using the hostname"
echo "'flink-jobmanager', which will resolve to the current IP automatically."

