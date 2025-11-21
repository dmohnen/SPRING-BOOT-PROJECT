#!/bin/bash
# Fix SQL Gateway trying to connect to 0.0.0.0:8081

echo "=== Fixing 0.0.0.0:8081 Connection Issue ==="
echo ""

echo "The problem: SQL Gateway is trying to connect to 0.0.0.0:8081"
echo "0.0.0.0 is a bind address, not a connect address!"
echo ""

echo "1. Stopping SQL Gateway..."
podman stop sql-gateway
podman rm sql-gateway

echo ""
echo "2. Getting Job Manager IP..."
JM_IP=$(podman inspect flink-jobmanager | grep -A 3 "IPAddress" | grep "10\." | head -1 | awk '{print $2}' | tr -d '",')
echo "   Job Manager IP: $JM_IP"

echo ""
echo "3. Starting SQL Gateway with explicit Job Manager address..."
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager
jobmanager.rpc.port=6123
rest.address=flink-jobmanager
rest.port=8081" \
  -p 8083:8083 \
  flink:1.17.2-scala_2.12 \
  bash -c 'bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083'

echo ""
echo "4. Waiting for SQL Gateway to start (10 seconds)..."
sleep 10

echo ""
echo "5. Testing..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "   ✓ SQL Gateway is running"
else
    echo "   ✗ SQL Gateway is not responding"
fi

echo ""
echo "6. Checking logs for connection attempts..."
podman logs sql-gateway --tail 20 2>&1 | grep -i "0.0.0.0\|jobmanager\|connection" | tail -5

echo ""
echo "=== Done ==="
echo ""
echo "If still getting 0.0.0.0:8081 errors, the SQL Gateway might be using"
echo "a cached config. Try using gateway mode instead:"
echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083"

