#!/bin/bash
# Fix NoRouteToHostException by ensuring proper network connectivity

set -e

echo "=== Fixing NoRouteToHostException ==="
echo ""

echo "1. Connecting Job Manager to kafka_default network..."
podman network connect kafka_default flink-jobmanager 2>/dev/null && echo "  ✓ Connected" || echo "  Already connected"

echo ""
echo "2. Ensuring SQL Gateway is on both networks..."
if podman inspect sql-gateway 2>/dev/null | python3 -c "import sys, json; nets = json.load(sys.stdin)[0]['NetworkSettings']['Networks']; print('kafka_default' in nets and 'flink-network' in nets)" | grep -q "True"; then
    echo "  ✓ SQL Gateway is on both networks"
else
    echo "  ⚠ SQL Gateway may need network connections"
    podman network connect kafka_default sql-gateway 2>/dev/null || true
    podman network connect flink-network sql-gateway 2>/dev/null || true
fi

echo ""
echo "3. Restarting components..."
podman restart flink-jobmanager
echo "  Waiting for Job Manager (10 seconds)..."
sleep 10

if curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "  ✓ Job Manager is accessible"
else
    echo "  ⚠ Job Manager may not be ready yet"
fi

podman restart sql-gateway
echo "  Waiting for SQL Gateway (10 seconds)..."
sleep 10

if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "  ✓ SQL Gateway is accessible"
else
    echo "  ⚠ SQL Gateway may not be ready yet"
fi

echo ""
echo "4. Testing connectivity..."
echo "  Testing SQL Gateway -> Job Manager..."
if podman exec sql-gateway bash -c 'timeout 2 bash -c "</dev/tcp/flink-jobmanager/8081"' 2>/dev/null; then
    echo "    ✓ Can connect to flink-jobmanager:8081"
else
    echo "    ✗ Cannot connect to flink-jobmanager:8081"
fi

echo "  Testing SQL Gateway -> Kafka..."
if podman exec sql-gateway bash -c 'timeout 2 bash -c "</dev/tcp/kafka/9092"' 2>/dev/null; then
    echo "    ✓ Can connect to kafka:9092"
else
    KAFKA_IP=$(podman inspect kafka 2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin)[0]['NetworkSettings']['Networks'].get('kafka_default', {}).get('IPAddress', 'not found'))" 2>/dev/null || echo "unknown")
    echo "    ✗ Cannot connect to kafka:9092"
    echo "    Kafka IP: $KAFKA_IP"
    echo "    Try using IP address in CREATE TABLE: '$KAFKA_IP:9092'"
fi

echo ""
echo "=== Done ==="
echo ""
echo "Check logs for errors:"
echo "  podman logs sql-gateway --tail 30 | grep -i 'noroutetohost\|error'"
echo "  podman logs flink-jobmanager --tail 30 | grep -i 'error'"

