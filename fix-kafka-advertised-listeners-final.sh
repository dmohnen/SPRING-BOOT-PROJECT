#!/bin/bash
# Fix Kafka advertised.listeners to prevent 127.0.0.1 connection issues

set -e

echo "=== Fixing Kafka advertised.listeners ==="
echo ""

KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep kafka | head -1)

if [ -z "$KAFKA_CONTAINER" ]; then
    echo "Error: Kafka container not found"
    exit 1
fi

echo "Kafka container: $KAFKA_CONTAINER"
echo ""

# Get Kafka IP
KAFKA_IP=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   kafka_net=[k for k in nets.keys() if 'kafka' in k.lower()]; \
   print(nets[kafka_net[0]].get('IPAddress', '') if kafka_net and nets[kafka_net[0]].get('IPAddress') else '')" 2>/dev/null)

echo "Kafka IP: $KAFKA_IP"
echo ""

# Get Kafka image and networks
KAFKA_IMAGE=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; print(json.load(sys.stdin)[0].get('Config', {}).get('Image', ''))")

NETWORKS=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   print(' '.join([f\"--network {k}\" for k in nets.keys()]))" 2>/dev/null)

# Get environment variables (preserve important ones)
KAFKA_ENV=$(podman inspect $KAFKA_CONTAINER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   env=d.get('Config', {}).get('Env', []); \
   kafka_env=[e for e in env if 'KAFKA' in e.upper() and 'ADVERTISED' not in e.upper()]; \
   print(' '.join([f\"-e {e}\" for e in kafka_env]))")

echo "Stopping Kafka..."
podman stop $KAFKA_CONTAINER
podman rm $KAFKA_CONTAINER

echo ""
echo "Starting Kafka with correct advertised.listeners..."
echo "Using: KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://kafka:9092"
echo ""

podman run -d \
  --name kafka \
  $NETWORKS \
  -e KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://kafka:9092 \
  -e KAFKA_LISTENERS=PLAINTEXT://0.0.0.0:9092 \
  -e KAFKA_LISTENER_SECURITY_PROTOCOL_MAP=PLAINTEXT:PLAINTEXT \
  -e KAFKA_INTER_BROKER_LISTENER_NAME=PLAINTEXT \
  -e KAFKA_ZOOKEEPER_CONNECT=zookeeper:2181 \
  -e KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR=1 \
  $KAFKA_ENV \
  $KAFKA_IMAGE

echo "✓ Kafka restarted"
echo ""
echo "Waiting for Kafka to start (15 seconds)..."
sleep 15

echo ""
echo "Verifying..."
if podman ps --format "{{.Names}}" | grep -q "^kafka$"; then
    echo "✓ Kafka is running"
    echo ""
    echo "Checking KAFKA_ADVERTISED_LISTENERS..."
    podman exec kafka env | grep KAFKA_ADVERTISED_LISTENERS || echo "⚠ Not set (may use default)"
    echo ""
    echo "=== Fix Complete ==="
    echo ""
    echo "Kafka is now configured to advertise 'kafka:9092' instead of '127.0.0.1:9092'"
    echo "Flink should now be able to connect without the localhost error."
else
    echo "✗ Kafka failed to start"
    echo "Check logs: podman logs kafka"
fi

