#!/bin/bash
# Fix Kafka port mapping so host can connect

set -e

echo "=== Fixing Kafka Port Mapping ==="
echo ""

KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep kafka | head -1)

if [ -z "$KAFKA_CONTAINER" ]; then
    echo "Error: Kafka container not found"
    exit 1
fi

echo "Kafka container: $KAFKA_CONTAINER"
echo ""

# Check if port is already mapped
PORT_MAPPED=$(podman ps | grep kafka | grep -o "0.0.0.0:[0-9]*->9092" | cut -d: -f2 | cut -d- -f1)

if [ -n "$PORT_MAPPED" ]; then
    echo "✓ Kafka port is already mapped to localhost:$PORT_MAPPED"
    echo ""
    echo "Update application.properties to use:"
    echo "  spring.kafka.bootstrap-servers=localhost:$PORT_MAPPED"
    exit 0
fi

echo "Kafka port is NOT mapped to localhost"
echo ""

# Get Kafka configuration
KAFKA_IMAGE=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; print(json.load(sys.stdin)[0].get('Config', {}).get('Image', ''))")

NETWORKS=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   print(' '.join([f\"--network {k}\" for k in nets.keys()]))" 2>/dev/null)

# Get environment variables
KAFKA_ENV=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   env=d.get('Config', {}).get('Env', []); \
   print(' '.join([f\"-e {e}\" for e in env]))")

echo "Restarting Kafka with port mapping..."
echo ""

# Stop and remove
podman stop $KAFKA_CONTAINER
podman rm $KAFKA_CONTAINER

# Start with port mapping
podman run -d \
  --name kafka \
  $NETWORKS \
  -p 9092:9092 \
  $KAFKA_ENV \
  $KAFKA_IMAGE

echo "✓ Kafka restarted with port mapping"
echo ""
echo "Waiting for Kafka to start (20 seconds)..."
sleep 20

echo ""
echo "=== Update application.properties ==="
echo ""
echo "Now update application.properties to use:"
echo "  spring.kafka.bootstrap-servers=localhost:9092"
echo ""
echo "Or keep using IP if you prefer:"
KAFKA_IP=$(podman inspect kafka | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   kafka_net=[k for k in nets.keys() if 'kafka' in k.lower()]; \
   print(nets[kafka_net[0]].get('IPAddress', '') if kafka_net and nets[kafka_net[0]].get('IPAddress') else '')" 2>/dev/null)
echo "  spring.kafka.bootstrap-servers=$KAFKA_IP:9092"

