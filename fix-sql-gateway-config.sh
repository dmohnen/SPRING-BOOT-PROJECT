#!/bin/bash
# Fix SQL Gateway Job Manager configuration

echo "=== Fixing SQL Gateway Configuration ==="
echo ""

echo "1. Checking current configuration..."
CURRENT=$(podman exec sql-gateway cat /opt/flink/conf/flink-conf.yaml 2>/dev/null | grep "jobmanager.rpc.address" | head -1)
echo "   Current: $CURRENT"

echo ""
echo "2. Updating to use 'flink-jobmanager'..."
podman exec sql-gateway sed -i 's/jobmanager.rpc.address:.*/jobmanager.rpc.address: flink-jobmanager/' /opt/flink/conf/flink-conf.yaml

echo ""
echo "3. Verifying change..."
NEW=$(podman exec sql-gateway cat /opt/flink/conf/flink-conf.yaml 2>/dev/null | grep "jobmanager.rpc.address" | head -1)
echo "   New: $NEW"

echo ""
echo "4. Restarting SQL Gateway..."
podman restart sql-gateway

echo ""
echo "5. Waiting for SQL Gateway to start (10 seconds)..."
sleep 10

echo ""
echo "6. Testing SQL Gateway..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "   ✓ SQL Gateway is running"
else
    echo "   ✗ SQL Gateway is not responding"
fi

echo ""
echo "=== Done ==="
echo ""
echo "Now try connecting to SQL Client:"
echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh embedded"
echo ""
echo "Or use SQL Gateway mode:"
echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e http://localhost:8083"

