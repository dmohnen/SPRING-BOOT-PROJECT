#!/bin/bash
# Diagnose Kafka describeTopics timeout issue

set -e

echo "=== Diagnosing Kafka describeTopics Timeout ==="
echo ""

# Check Zookeeper
echo "1. Checking Zookeeper..."
if podman ps | grep -q zookeeper; then
    echo "   ✓ Zookeeper is running"
else
    echo "   ✗ Zookeeper is NOT running (Kafka needs it!)"
    exit 1
fi

# Check Kafka
echo ""
echo "2. Checking Kafka..."
if podman ps | grep -q "^kafka$"; then
    echo "   ✓ Kafka is running"
else
    echo "   ✗ Kafka is NOT running"
    exit 1
fi

# Check Kafka configuration
echo ""
echo "3. Checking Kafka listener configuration..."
KAFKA_LISTENERS=$(podman exec kafka env | grep "^KAFKA_LISTENERS=" | cut -d'=' -f2 || echo "NOT SET")
KAFKA_ADVERTISED=$(podman exec kafka env | grep "^KAFKA_ADVERTISED_LISTENERS=" | cut -d'=' -f2 || echo "NOT SET")

echo "   KAFKA_LISTENERS: $KAFKA_LISTENERS"
echo "   KAFKA_ADVERTISED_LISTENERS: $KAFKA_ADVERTISED"

if echo "$KAFKA_ADVERTISED" | grep -q "127.0.0.1\|localhost"; then
    echo "   ⚠ WARNING: Kafka is advertising localhost/127.0.0.1"
    echo "   This will cause Flink to fail connecting!"
fi

# Check network connectivity
echo ""
echo "4. Testing network connectivity from Task Manager..."
TASK_MANAGER=$(podman ps --format "{{.Names}}" | grep "flink-taskmanager" | head -1)

if [ -z "$TASK_MANAGER" ]; then
    echo "   ⚠ No Task Manager found"
else
    echo "   Testing $TASK_MANAGER -> Kafka..."
    
    # Test hostname
    if podman exec $TASK_MANAGER bash -c "timeout 3 bash -c 'cat < /dev/null > /dev/tcp/kafka/9092' 2>&1" > /dev/null 2>&1; then
        echo "     ✓ Can connect via hostname 'kafka:9092'"
    else
        echo "     ✗ Cannot connect via hostname"
    fi
    
    # Test IP
    KAFKA_IP=$(podman inspect kafka | python3 -c \
      "import sys, json; d=json.load(sys.stdin)[0]; \
       nets=d.get('NetworkSettings', {}).get('Networks', {}); \
       kafka_net=[k for k in nets.keys() if 'kafka' in k.lower()]; \
       print(nets[kafka_net[0]].get('IPAddress', '') if kafka_net and nets[kafka_net[0]].get('IPAddress') else '')" 2>/dev/null)
    
    if [ -n "$KAFKA_IP" ]; then
        if podman exec $TASK_MANAGER bash -c "timeout 3 bash -c 'cat < /dev/null > /dev/tcp/$KAFKA_IP/9092' 2>&1" > /dev/null 2>&1; then
            echo "     ✓ Can connect via IP '$KAFKA_IP:9092'"
        else
            echo "     ✗ Cannot connect via IP"
        fi
    fi
fi

# Check if topic exists
echo ""
echo "5. Checking if 'user-actions' topic exists..."
if podman exec kafka kafka-topics --bootstrap-server localhost:9092 --list 2>/dev/null | grep -q "user-actions"; then
    echo "   ✓ Topic 'user-actions' exists"
else
    echo "   ⚠ Topic 'user-actions' may not exist"
    echo "   This could cause describeTopics to fail"
fi

# Check Kafka logs
echo ""
echo "6. Checking Kafka logs for errors..."
ERROR_COUNT=$(podman logs kafka --tail 50 2>&1 | grep -iE "error|exception|timeout" | wc -l | xargs)
if [ "$ERROR_COUNT" -gt 0 ]; then
    echo "   ⚠ Found $ERROR_COUNT error(s) in recent logs:"
    podman logs kafka --tail 50 2>&1 | grep -iE "error|exception|timeout" | tail -3
else
    echo "   ✓ No errors in recent logs"
fi

echo ""
echo "=== Recommendations ==="
echo ""
echo "If describeTopics still times out:"
echo ""
echo "1. Use IP address in CREATE TABLE (already in flink-kafka-table-working.sql)"
echo "2. Increase timeouts (already done)"
echo "3. Restart Kafka with correct KAFKA_LISTENERS:"
echo "   ./fix-kafka-advertised-listeners-final.sh"
echo ""
echo "4. Check if Kafka is fully ready:"
echo "   podman logs kafka --tail 20"
echo ""
echo "5. Verify network:"
echo "   podman network inspect kafka_default | grep -A 10 kafka"

