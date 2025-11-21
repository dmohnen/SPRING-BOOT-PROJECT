#!/bin/bash
# Restart Kafka with correct advertised.listeners for Flink connectivity

set -e

echo "=== Restarting Kafka with Fixed advertised.listeners ==="
echo ""

# Get current Kafka container info
KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep kafka | head -1)

if [ -z "$KAFKA_CONTAINER" ]; then
    echo "Error: Kafka container not found"
    exit 1
fi

echo "Current Kafka container: $KAFKA_CONTAINER"
echo ""

# Get Kafka image
KAFKA_IMAGE=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; print(json.load(sys.stdin)[0].get('Config', {}).get('Image', ''))")

echo "Kafka image: $KAFKA_IMAGE"
echo ""

# Get all networks Kafka is on
echo "Kafka networks:"
podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   [print(f\"  - {k}\") for k in nets.keys()]"

echo ""

# Get environment variables (preserve important ones)
echo "Preserving Kafka environment variables..."
KAFKA_ENV=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   env=d.get('Config', {}).get('Env', []); \
   kafka_env=[e for e in env if 'KAFKA' in e.upper() and 'ADVERTISED' not in e.upper()]; \
   print(' '.join([f\"-e {e}\" for e in kafka_env]))")

echo ""

# Stop and remove current Kafka
echo "Stopping current Kafka container..."
podman stop $KAFKA_CONTAINER
podman rm $KAFKA_CONTAINER

echo ""

# Get networks
NETWORKS=$(podman inspect $KAFKA_CONTAINER 2>/dev/null | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   print(' '.join([f\"--network {k}\" for k in nets.keys()]))" 2>/dev/null || echo "--network kafka_default")

# Start Kafka with fixed advertised.listeners
echo "Starting Kafka with KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://kafka:9092..."
echo ""

podman run -d \
  --name kafka \
  $NETWORKS \
  -e KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://kafka:9092 \
  -e KAFKA_LISTENER_SECURITY_PROTOCOL_MAP=PLAINTEXT:PLAINTEXT \
  -e KAFKA_INTER_BROKER_LISTENER_NAME=PLAINTEXT \
  -e KAFKA_ZOOKEEPER_CONNECT=zookeeper:2181 \
  -e KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR=1 \
  $KAFKA_ENV \
  $KAFKA_IMAGE

echo "✓ Kafka restarted"
echo ""

echo "Waiting for Kafka to start (10 seconds)..."
sleep 10

echo ""

# Verify
echo "Verifying Kafka is running..."
if podman ps --format "{{.Names}}" | grep -q "^kafka$"; then
    echo "✓ Kafka is running"
    
    echo ""
    echo "Checking KAFKA_ADVERTISED_LISTENERS..."
    podman exec kafka env | grep KAFKA_ADVERTISED_LISTENERS || echo "⚠ Not set (may use default)"
    
    echo ""
    echo "=== Kafka Restart Complete ==="
    echo ""
    echo "Kafka is now configured to advertise 'kafka:9092'"
    echo "Flink should now be able to connect without timeout errors."
    echo ""
    echo "Try your Flink SQL query again!"
else
    echo "✗ Kafka failed to start"
    echo "Check logs: podman logs kafka"
fi

