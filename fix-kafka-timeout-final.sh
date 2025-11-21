#!/bin/bash
# Comprehensive fix for Kafka timeout issues

set -e

echo "=== Fixing Kafka Timeout Issues ==="
echo ""

# 1. Check Task Manager networks
echo "1. Checking Task Manager networks..."
TASK_MANAGERS=$(podman ps --format "{{.Names}}" | grep "flink-taskmanager" || true)

if [ -z "$TASK_MANAGERS" ]; then
    echo "   ⚠ No Task Managers found"
else
    for tm in $TASK_MANAGERS; do
        echo "   Checking $tm..."
        if podman inspect $tm 2>/dev/null | python3 -c \
          "import sys, json; d=json.load(sys.stdin)[0]; \
           nets=d.get('NetworkSettings', {}).get('Networks', {}); \
           exit(0 if 'kafka_default' in nets else 1)" 2>/dev/null; then
            echo "     ✓ On kafka_default network"
        else
            echo "     ✗ Not on kafka_default - connecting..."
            podman network connect kafka_default $tm
            podman restart $tm
            echo "     ✓ Connected and restarted"
        fi
    done
fi

echo ""

# 2. Get Kafka information
echo "2. Getting Kafka information..."
KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep kafka | head -1)

if [ -z "$KAFKA_CONTAINER" ]; then
    echo "   ✗ Kafka container not found"
    exit 1
fi

echo "   Kafka container: $KAFKA_CONTAINER"

KAFKA_IP=$(podman inspect $KAFKA_CONTAINER 2>/dev/null | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   kafka_net=[k for k in nets.keys() if 'kafka' in k.lower()]; \
   print(nets[kafka_net[0]].get('IPAddress', '') if kafka_net else '')" 2>/dev/null)

echo "   Kafka IP: $KAFKA_IP"

echo ""

# 3. Test connectivity
echo "3. Testing connectivity from Task Managers..."

for tm in $TASK_MANAGERS; do
    echo "   Testing $tm -> Kafka..."
    
    # Test hostname
    if podman exec $tm bash -c "timeout 3 bash -c 'cat < /dev/null > /dev/tcp/kafka/9092' 2>&1" > /dev/null 2>&1; then
        echo "     ✓ Can connect via hostname 'kafka:9092'"
    else
        echo "     ✗ Cannot connect via hostname"
        
        # Test IP
        if [ -n "$KAFKA_IP" ]; then
            if podman exec $tm bash -c "timeout 3 bash -c 'cat < /dev/null > /dev/tcp/$KAFKA_IP/9092' 2>&1" > /dev/null 2>&1; then
                echo "     ✓ Can connect via IP '$KAFKA_IP:9092'"
                echo ""
                echo "     ⚠ Use IP address in CREATE TABLE:"
                echo "        'properties.bootstrap.servers' = '$KAFKA_IP:9092'"
            else
                echo "     ✗ Cannot connect via IP either"
            fi
        fi
    fi
done

echo ""

# 4. Check Kafka is listening
echo "4. Checking if Kafka is listening on port 9092..."
if podman exec $KAFKA_CONTAINER bash -c "timeout 3 bash -c 'cat < /dev/null > /dev/tcp/localhost/9092' 2>&1" > /dev/null 2>&1; then
    echo "   ✓ Kafka is listening on 9092"
else
    echo "   ✗ Kafka may not be listening on 9092"
    echo "   Check Kafka configuration and logs"
fi

echo ""

# 5. Summary
echo "=== Summary ==="
echo ""
echo "If you still get timeout errors, try:"
echo ""
echo "1. Use IP address instead of hostname in CREATE TABLE:"
echo "   'properties.bootstrap.servers' = '$KAFKA_IP:9092'"
echo ""
echo "2. Verify Kafka is running:"
echo "   podman ps | grep kafka"
echo ""
echo "3. Check Kafka logs:"
echo "   podman logs $KAFKA_CONTAINER --tail 20"
echo ""
echo "4. Test connectivity manually:"
echo "   podman exec flink-taskmanager-1 bash -c 'timeout 3 bash -c \"cat < /dev/null > /dev/tcp/kafka/9092\"'"

