#!/bin/bash
# Reliable SQL Gateway startup script
# Uses direct IP address to avoid hostname resolution issues

set -e

echo "=== Starting SQL Gateway (Flink 2.1.1) ==="
echo ""

# Check Job Manager is running
if ! podman ps | grep -q flink-jobmanager; then
    echo "⚠ Job Manager is not running. Starting it..."
    podman start flink-jobmanager
    echo "Waiting for Job Manager to start (15 seconds)..."
    sleep 15
fi

# Verify Job Manager is accessible
if ! curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "✗ Job Manager is not responding on port 8081"
    echo "Check: podman logs flink-jobmanager"
    exit 1
fi

echo "✓ Job Manager is running"

# Get Job Manager IP address
echo "Getting Job Manager IP address..."
JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | \
    python3 -c "import sys, json; \
    data = json.load(sys.stdin); \
    print(data[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

if [ -z "$JM_IP" ]; then
    echo "✗ Could not get Job Manager IP. Is it on flink-network?"
    exit 1
fi

echo "✓ Job Manager IP: $JM_IP"

# Stop and remove existing SQL Gateway
if podman ps -a | grep -q sql-gateway; then
    echo "Stopping existing SQL Gateway..."
    podman stop sql-gateway 2>/dev/null
    podman rm sql-gateway 2>/dev/null
fi

# Start SQL Gateway
echo "Starting SQL Gateway..."
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:latest \
  bash -c "find /opt/flink/conf -name 'flink-conf.yaml' -exec sed -i 's/^rest.address:.*/rest.address: $JM_IP/' {} \; 2>/dev/null || true; \
           find /opt/flink/conf -name 'flink-conf.yaml' -exec sed -i 's/^jobmanager.rpc.address:.*/jobmanager.rpc.address: flink-jobmanager/' {} \; 2>/dev/null || true; \
           bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083 \
           -Drest.address=$JM_IP \
           -Drest.port=8081 \
           -Djobmanager.rpc.address=flink-jobmanager"

echo "Waiting for SQL Gateway to start (10 seconds)..."
sleep 10

# Verify SQL Gateway is running
if ! curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✗ SQL Gateway is not responding"
    echo "Check logs: podman logs sql-gateway"
    exit 1
fi

echo "✓ SQL Gateway is running"

# Test query
echo ""
echo "Testing query execution..."
if ./use-flink-rest-api.sh "SELECT 'hello world';" 2>&1 | grep -q "operationHandle"; then
    echo "✓ Query executed successfully"
else
    echo "⚠ Query execution had issues (check logs)"
fi

# Check for errors
echo ""
echo "Checking for connection errors..."
ERRORS=$(podman logs sql-gateway --tail 30 2>&1 | \
    grep -i "connection refused.*0.0.0.0:8081" | tail -3)

if [ -z "$ERRORS" ]; then
    echo "✓ No connection refused errors found"
else
    echo "⚠ Found some connection errors (may be from retries):"
    echo "$ERRORS"
    echo ""
    echo "Note: If you see 'Successfully submitted job' in logs, queries are working."
fi

# Check for successful submissions
SUCCESS=$(podman logs sql-gateway --tail 50 2>&1 | \
    grep -i "successfully submitted" | tail -1)

if [ -n "$SUCCESS" ]; then
    echo "✓ Recent successful job submission found"
fi

echo ""
echo "=== Done ==="
echo ""
echo "SQL Gateway is ready!"
echo ""
echo "Use:"
echo "  ./use-flink-rest-api.sh \"SELECT 'hello world';\""
echo "  OR"
echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083"
echo ""
echo "Check logs:"
echo "  podman logs sql-gateway --tail 50"

