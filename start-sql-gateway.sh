#!/bin/bash
# Start SQL Gateway with correct configuration

echo "=== Starting Flink SQL Gateway ==="
echo ""

# Stop and remove existing container if it exists
if podman ps -a | grep -q sql-gateway; then
    echo "Stopping existing SQL Gateway..."
    podman stop sql-gateway 2>/dev/null
    podman rm sql-gateway 2>/dev/null
fi

echo "Starting SQL Gateway..."
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager" \
  -p 8083:8083 \
  flink:1.17.2-scala_2.12 \
  bash -c 'bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=localhost \
           -Dsql-gateway.endpoint.rest.port=8081'

echo ""
echo "Waiting for SQL Gateway to start (10 seconds)..."
sleep 10

echo ""
echo "Testing SQL Gateway..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ SQL Gateway is running on http://localhost:8083"
else
    echo "✗ SQL Gateway is not responding"
    echo "Check logs: podman logs sql-gateway"
fi

echo ""
echo "=== Done ==="
echo ""
echo "Connect using:"
echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083"

