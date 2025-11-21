#!/bin/bash
# Comprehensive diagnosis of NoRouteToHostException

echo "=== Comprehensive NoRouteToHostException Diagnosis ==="
echo ""

echo "1. Checking container status..."
podman ps --format "{{.Names}}\t{{.Status}}" | grep -E "sql-gateway|flink-jobmanager|kafka" || echo "  Some containers may not be running"
echo ""

echo "2. Checking recent errors..."
echo "SQL Gateway errors:"
podman logs sql-gateway --tail 50 2>&1 | grep -i "noroutetohost\|no route" | tail -5 || echo "  No recent NoRouteToHostException in SQL Gateway"
echo ""

echo "Job Manager errors:"
podman logs flink-jobmanager --tail 50 2>&1 | grep -i "noroutetohost\|no route" | tail -5 || echo "  No recent NoRouteToHostException in Job Manager"
echo ""

echo "3. Network configuration..."
echo "SQL Gateway networks:"
podman inspect sql-gateway 2>/dev/null | python3 -c "import sys, json; nets = json.load(sys.stdin)[0]['NetworkSettings']['Networks']; [print(f'  {net}: {info.get(\"IPAddress\", \"no IP\")}') for net, info in nets.items()]" || echo "  Cannot inspect SQL Gateway"
echo ""

echo "Job Manager networks:"
podman inspect flink-jobmanager 2>/dev/null | python3 -c "import sys, json; nets = json.load(sys.stdin)[0]['NetworkSettings']['Networks']; [print(f'  {net}: {info.get(\"IPAddress\", \"no IP\")}') for net, info in nets.items()]" || echo "  Cannot inspect Job Manager"
echo ""

echo "Kafka networks:"
KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep -i kafka | head -1)
if [ -n "$KAFKA_CONTAINER" ]; then
    podman inspect "$KAFKA_CONTAINER" 2>/dev/null | python3 -c "import sys, json; nets = json.load(sys.stdin)[0]['NetworkSettings']['Networks']; [print(f'  {net}: {info.get(\"IPAddress\", \"no IP\")}') for net, info in nets.items()]" || echo "  Cannot inspect Kafka"
else
    echo "  Kafka container not found"
fi
echo ""

echo "4. Connectivity tests..."
echo "SQL Gateway -> Job Manager (flink-jobmanager:8081):"
podman exec sql-gateway bash -c 'timeout 2 bash -c "</dev/tcp/flink-jobmanager/8081" 2>&1' && echo "  ✓ Connected" || echo "  ✗ FAILED"
echo ""

echo "SQL Gateway -> Job Manager (IP:8081):"
JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin)[0]['NetworkSettings']['Networks'].get('flink-network', {}).get('IPAddress', ''))" 2>/dev/null || echo "")
if [ -n "$JM_IP" ] && [ "$JM_IP" != "" ]; then
    podman exec sql-gateway bash -c "timeout 2 bash -c '</dev/tcp/$JM_IP/8081' 2>&1" && echo "  ✓ Connected to $JM_IP:8081" || echo "  ✗ FAILED to connect to $JM_IP:8081"
else
    echo "  Cannot determine Job Manager IP"
fi
echo ""

echo "SQL Gateway -> Kafka (kafka:9092):"
podman exec sql-gateway bash -c 'timeout 2 bash -c "</dev/tcp/kafka/9092" 2>&1' && echo "  ✓ Connected" || echo "  ✗ FAILED"
echo ""

if [ -n "$KAFKA_CONTAINER" ]; then
    KAFKA_IP=$(podman inspect "$KAFKA_CONTAINER" 2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin)[0]['NetworkSettings']['Networks'].get('kafka_default', {}).get('IPAddress', ''))" 2>/dev/null || echo "")
    if [ -n "$KAFKA_IP" ] && [ "$KAFKA_IP" != "" ]; then
        echo "SQL Gateway -> Kafka (IP:9092):"
        podman exec sql-gateway bash -c "timeout 2 bash -c '</dev/tcp/$KAFKA_IP/9092' 2>&1" && echo "  ✓ Connected to $KAFKA_IP:9092" || echo "  ✗ FAILED to connect to $KAFKA_IP:9092"
        echo ""
    fi
fi

echo "5. Configuration check..."
echo "SQL Gateway config (rest.address):"
podman exec sql-gateway cat /opt/flink/conf/config.yaml 2>/dev/null | grep -E "rest.address|jobmanager" | head -3 || echo "  Config file not found or cannot read"
echo ""

echo "6. Recent query/statement attempts:"
podman logs sql-gateway --tail 100 2>&1 | grep -i "statement\|query\|CREATE TABLE\|SELECT" | tail -5 || echo "  No recent queries found"
echo ""

echo "=== Diagnosis Complete ==="
echo ""
echo "If you see FAILED connections above, that's likely the source of NoRouteToHostException"
echo "Check the specific connection that's failing and ensure:"
echo "  1. Both containers are on the same network"
echo "  2. The target service is running and listening"
echo "  3. No firewall is blocking the connection"

