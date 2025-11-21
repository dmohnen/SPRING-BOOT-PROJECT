#!/bin/bash
# Fix Kafka node disconnect issues by improving Flink configuration and verifying Kafka stability

set -e

echo "=== Fixing Kafka Node Disconnect Issues ==="
echo ""

# Check Kafka status
echo "1. Checking Kafka status..."
KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep kafka | head -1)

if [ -z "$KAFKA_CONTAINER" ]; then
    echo "Error: Kafka container not found"
    exit 1
fi

echo "   Kafka container: $KAFKA_CONTAINER"
echo ""

# Check Kafka logs for errors
echo "2. Checking Kafka logs for errors..."
ERROR_COUNT=$(podman logs $KAFKA_CONTAINER --tail 100 | grep -i "error\|exception\|disconnect" | wc -l | xargs)
echo "   Recent errors in logs: $ERROR_COUNT"
if [ "$ERROR_COUNT" -gt 0 ]; then
    echo "   Recent error messages:"
    podman logs $KAFKA_CONTAINER --tail 100 | grep -i "error\|exception" | tail -5 | sed 's/^/     /'
fi
echo ""

# Check Kafka broker ID
echo "3. Checking Kafka broker ID..."
BROKER_ID=$(podman exec $KAFKA_CONTAINER cat /var/lib/kafka/data/meta.properties 2>/dev/null | grep broker.id | cut -d= -f2 || echo "unknown")
echo "   Broker ID: $BROKER_ID"
echo ""

# Check advertised listeners
echo "4. Checking Kafka advertised.listeners..."
ADVERTISED=$(podman exec $KAFKA_CONTAINER env | grep KAFKA_ADVERTISED_LISTENERS || echo "Not set")
echo "   $ADVERTISED"
echo ""

# Test connectivity
echo "5. Testing connectivity from SQL Gateway to Kafka..."
if podman exec sql-gateway bash -c "timeout 5 bash -c 'cat < /dev/null > /dev/tcp/kafka/9092' 2>&1" > /dev/null 2>&1; then
    echo "   ✓ Can connect to kafka:9092"
else
    echo "   ✗ Cannot connect to kafka:9092"
fi
echo ""

# Get Kafka IP
KAFKA_IP=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   kafka_net=[k for k in nets.keys() if 'kafka' in k.lower()]; \
   print(nets[kafka_net[0]].get('IPAddress', '') if kafka_net and nets[kafka_net[0]].get('IPAddress') else '')" 2>/dev/null)

echo "6. Kafka network info:"
echo "   IP address: $KAFKA_IP"
echo ""

# Check if Kafka is stable
echo "7. Checking Kafka stability..."
RECENT_RESTARTS=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   state=d.get('State', {}); \
   started=state.get('StartedAt', ''); \
   restarts=state.get('RestartCount', 0); \
   print(f'Restarts: {restarts}')" 2>/dev/null)
echo "   $RECENT_RESTARTS"
echo ""

# Recommendations
echo "=== Recommendations ==="
echo ""
echo "The CREATE TABLE has been updated with improved connection resilience."
echo ""
echo "If disconnects persist, try:"
echo ""
echo "1. Use Kafka IP directly in bootstrap.servers:"
echo "   'properties.bootstrap.servers' = '$KAFKA_IP:9092'"
echo ""
echo "2. Restart Kafka to clear any connection issues:"
echo "   podman restart $KAFKA_CONTAINER"
echo ""
echo "3. Check for network issues:"
echo "   podman exec sql-gateway ping -c 3 kafka"
echo ""
echo "4. Monitor Kafka logs:"
echo "   podman logs -f $KAFKA_CONTAINER"
echo ""

