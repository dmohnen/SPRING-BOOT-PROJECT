#!/bin/bash
# Fix Kafka advertised.listeners configuration

set -e

echo "=== Fixing Kafka advertised.listeners ==="
echo ""

# Get Kafka container
KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep kafka | head -1)

if [ -z "$KAFKA_CONTAINER" ]; then
    echo "Error: Kafka container not found"
    exit 1
fi

echo "Kafka container: $KAFKA_CONTAINER"
echo ""

# Get Kafka IP on kafka_default network
KAFKA_IP=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   kafka_net=[k for k in nets.keys() if 'kafka' in k.lower()]; \
   print(nets[kafka_net[0]].get('IPAddress', '') if kafka_net else '')" 2>/dev/null)

echo "Kafka IP on kafka_default: $KAFKA_IP"
echo ""

# Check current configuration
echo "1. Checking current Kafka configuration..."

# Check if it's Confluent Platform
if podman exec $KAFKA_CONTAINER env | grep -q "CONFLUENT"; then
    echo "   Detected: Confluent Platform"
    echo ""
    echo "   Current KAFKA_ADVERTISED_LISTENERS:"
    podman exec $KAFKA_CONTAINER env | grep KAFKA_ADVERTISED_LISTENERS || echo "     Not set"
    echo ""
    echo "   Solution: Restart Kafka with:"
    echo "     KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://kafka:9092"
    echo ""
    echo "   Or use IP:"
    echo "     KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://$KAFKA_IP:9092"
    echo ""
    echo "   To fix, stop and restart Kafka with the environment variable:"
    echo "     podman stop $KAFKA_CONTAINER"
    echo "     podman rm $KAFKA_CONTAINER"
    echo "     podman run -d --name kafka --network kafka_default \\"
    echo "       -e KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://kafka:9092 \\"
    echo "       [your-kafka-image]"
    
elif podman exec $KAFKA_CONTAINER test -f /etc/kafka/server.properties 2>/dev/null; then
    echo "   Detected: Apache Kafka"
    echo ""
    echo "   Current advertised.listeners in server.properties:"
    podman exec $KAFKA_CONTAINER grep advertised.listeners /etc/kafka/server.properties 2>/dev/null || echo "     Not found"
    echo ""
    echo "   Current listeners in server.properties:"
    podman exec $KAFKA_CONTAINER grep "^listeners=" /etc/kafka/server.properties 2>/dev/null || echo "     Not found"
    echo ""
    echo "   Solution: Update /etc/kafka/server.properties:"
    echo "     advertised.listeners=PLAINTEXT://kafka:9092"
    echo ""
    echo "   Or use IP:"
    echo "     advertised.listeners=PLAINTEXT://$KAFKA_IP:9092"
    
else
    echo "   Unknown Kafka setup"
    echo "   Checking environment variables..."
    podman exec $KAFKA_CONTAINER env | grep -iE "kafka|advertised|listener" | head -10
fi

echo ""
echo "=== Alternative Solution ==="
echo ""
echo "If you can't change Kafka configuration, use IP address in Flink:"
echo ""
echo "In your CREATE TABLE, use:"
echo "  'properties.bootstrap.servers' = '$KAFKA_IP:9092'"
echo ""
echo "This bypasses the advertised.listeners issue."

