#!/bin/bash
# Comprehensive fix for SQL Client connection issues

echo "=== Fixing SQL Client Connection ==="
echo ""

echo "1. Stopping SQL Gateway..."
podman stop sql-gateway

echo ""
echo "2. Fixing flink-conf.yaml..."
# Create a fixed version
podman exec sql-gateway sh -c "
  # Remove old jobmanager.rpc.address line
  sed -i '/^jobmanager.rpc.address:/d' /opt/flink/conf/flink-conf.yaml
  # Add correct one
  echo 'jobmanager.rpc.address: flink-jobmanager' >> /opt/flink/conf/flink-conf.yaml
" 2>/dev/null || {
  echo "   Trying alternative method..."
  # Alternative: copy file out, modify, copy back
  podman cp sql-gateway:/opt/flink/conf/flink-conf.yaml /tmp/flink-conf.yaml
  sed -i 's/jobmanager.rpc.address:.*/jobmanager.rpc.address: flink-jobmanager/' /tmp/flink-conf.yaml
  podman cp /tmp/flink-conf.yaml sql-gateway:/opt/flink/conf/flink-conf.yaml
}

echo ""
echo "3. Verifying configuration..."
podman exec sql-gateway cat /opt/flink/conf/flink-conf.yaml | grep "jobmanager.rpc.address"

echo ""
echo "4. Starting SQL Gateway with environment variable override..."
podman start sql-gateway

# Also try setting via environment
podman stop sql-gateway
podman rm sql-gateway 2>/dev/null

# Recreate with correct environment
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager" \
  -p 8083:8083 \
  flink:1.17.2-scala_2.12 \
  bash -c "bin/sql-gateway.sh start --foreground" || {
  echo "   Recreate failed, trying to fix existing container..."
  podman start sql-gateway
}

echo ""
echo "5. Waiting for SQL Gateway to start (10 seconds)..."
sleep 10

echo ""
echo "6. Testing connections..."
echo "   SQL Gateway status:"
curl -s http://localhost:8083/info > /dev/null && echo "   ✓ SQL Gateway responding" || echo "   ✗ SQL Gateway not responding"

echo "   Job Manager status:"
curl -s http://localhost:8081/overview > /dev/null && echo "   ✓ Job Manager responding" || echo "   ✗ Job Manager not responding"

echo ""
echo "7. Testing SQL Gateway can resolve Job Manager..."
podman exec sql-gateway getent hosts flink-jobmanager > /dev/null && echo "   ✓ Can resolve flink-jobmanager" || echo "   ✗ Cannot resolve flink-jobmanager"

echo ""
echo "=== Done ==="
echo ""
echo "Try connecting now:"
echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh embedded"
echo ""
echo "If it still doesn't work, try using REST API instead:"
echo "  curl -X POST http://localhost:8083/v1/sessions -H 'Content-Type: application/json' -d '{\"session_name\":\"test\"}'"

