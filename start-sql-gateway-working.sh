#!/bin/bash
# Start SQL Gateway with working configuration (Flink 2.1.1)
# Uses JVM system properties instead of FLINK_PROPERTIES to avoid parsing issues

echo "=== Starting SQL Gateway (Flink 2.1.1) ==="
echo ""

# Stop and remove existing
if podman ps -a | grep -q sql-gateway; then
    echo "Stopping existing SQL Gateway..."
    podman stop sql-gateway 2>/dev/null
    podman rm sql-gateway 2>/dev/null
fi

echo "Starting SQL Gateway with JVM system properties..."
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:latest \
  bash -c 'bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083 \
           -Djobmanager.rpc.address=flink-jobmanager \
           -Drest.address=flink-jobmanager \
           -Drest.port=8081'

echo ""
echo "Waiting for SQL Gateway to start (10 seconds)..."
sleep 10

echo ""
echo "Testing SQL Gateway..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ SQL Gateway is running"
    
    echo ""
    echo "Testing query..."
    ./use-flink-rest-api.sh "SELECT 'hello world';" 2>&1 | tail -5
    
    echo ""
    echo "Checking for errors..."
    ERRORS=$(podman logs sql-gateway --tail 30 2>&1 | grep -i "UnknownHostException\|0.0.0.0:8081\|connection refused" | tail -3)
    if [ -z "$ERRORS" ]; then
        echo "  ✓ No connection errors found"
    else
        echo "  ⚠ Found errors:"
        echo "$ERRORS"
    fi
else
    echo "✗ SQL Gateway is not responding"
    echo "Check logs: podman logs sql-gateway"
fi

echo ""
echo "=== Done ==="
echo ""
echo "Use:"
echo "  ./use-flink-rest-api.sh \"SELECT 'hello world';\""
echo "  OR"
echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083"

