#!/bin/bash
# Fix SQL Gateway connection issues

echo "=== Fixing SQL Gateway Connection ==="
echo ""

echo "1. Checking Job Manager status..."
if podman ps | grep -q flink-jobmanager; then
    echo "   ✓ Job Manager is running"
    JM_IP=$(podman inspect flink-jobmanager | grep -A 3 "IPAddress" | grep "10\." | head -1 | awk '{print $2}' | tr -d '",')
    echo "   Job Manager IP: $JM_IP"
else
    echo "   ✗ Job Manager is NOT running!"
    echo "   Start it first: podman start flink-jobmanager"
    exit 1
fi

echo ""
echo "2. Checking SQL Gateway networks..."
SQL_NETWORKS=$(podman inspect sql-gateway | python3 -c "import sys, json; data=json.load(sys.stdin); networks = data[0]['NetworkSettings']['Networks']; print(','.join(networks.keys()))" 2>/dev/null)
echo "   SQL Gateway networks: $SQL_NETWORKS"

if [[ ! "$SQL_NETWORKS" == *"flink-network"* ]]; then
    echo "   ⚠ SQL Gateway not on flink-network, connecting..."
    podman network connect flink-network sql-gateway
fi

echo ""
echo "3. Testing connectivity..."
if podman exec sql-gateway getent hosts flink-jobmanager > /dev/null 2>&1; then
    echo "   ✓ SQL Gateway can resolve flink-jobmanager"
else
    echo "   ✗ SQL Gateway cannot resolve flink-jobmanager"
    echo "   Connecting to flink-network..."
    podman network connect flink-network sql-gateway 2>/dev/null
    podman restart sql-gateway
    sleep 5
fi

echo ""
echo "4. Fixing configuration..."
# The config file keeps resetting, so we'll set it via environment
echo "   Note: Config file may reset. Using environment variable method..."

echo ""
echo "5. Restarting SQL Gateway with correct config..."
podman stop sql-gateway
podman rm sql-gateway

echo "   Starting with correct configuration..."
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager" \
  -p 8083:8083 \
  flink:1.17.2-scala_2.12 \
  bash -c 'bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083'

echo ""
echo "6. Waiting for SQL Gateway to start (10 seconds)..."
sleep 10

echo ""
echo "7. Testing connections..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "   ✓ SQL Gateway REST API is accessible"
else
    echo "   ✗ SQL Gateway REST API is not accessible"
fi

if curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "   ✓ Job Manager REST API is accessible"
else
    echo "   ✗ Job Manager REST API is not accessible"
fi

echo ""
echo "=== Done ==="
echo ""
echo "Now try using REST API (most reliable):"
echo "  ./use-flink-rest-api.sh \"SELECT 'hello world';\""
echo ""
echo "Or gateway mode:"
echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083"

