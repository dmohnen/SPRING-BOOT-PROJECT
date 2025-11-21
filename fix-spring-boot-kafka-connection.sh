#!/bin/bash
# Fix Spring Boot connection to Kafka

set -e

echo "=== Fixing Spring Boot Kafka Connection ==="
echo ""

# Get Kafka IP
KAFKA_IP=$(podman inspect kafka | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   kafka_net=[k for k in nets.keys() if 'kafka' in k.lower()]; \
   print(nets[kafka_net[0]].get('IPAddress', '') if kafka_net and nets[kafka_net[0]].get('IPAddress') else '')" 2>/dev/null)

if [ -z "$KAFKA_IP" ]; then
    echo "Error: Could not determine Kafka IP"
    exit 1
fi

echo "Kafka IP: $KAFKA_IP"
echo ""

# Check if Spring Boot is running
SPRING_PID=$(ps aux | grep -i "DemoApplication\|spring-boot" | grep -v grep | awk '{print $2}' | head -1)

if [ -z "$SPRING_PID" ]; then
    echo "⚠ Spring Boot app is not running"
    echo ""
    echo "To start with correct Kafka connection:"
    echo "  export KAFKA_BOOTSTRAP_SERVERS=$KAFKA_IP:9092"
    echo "  mvn spring-boot:run"
else
    echo "Spring Boot is running (PID: $SPRING_PID)"
    echo ""
    echo "To fix the connection:"
    echo "  1. Stop the app (Ctrl+C or kill $SPRING_PID)"
    echo "  2. Set environment variable:"
    echo "     export KAFKA_BOOTSTRAP_SERVERS=$KAFKA_IP:9092"
    echo "  3. Restart: mvn spring-boot:run"
fi

echo ""
echo "=== Alternative: Use localhost if Kafka port is mapped ==="
KAFKA_PORT_MAPPED=$(podman ps | grep kafka | grep -o "0.0.0.0:[0-9]*->9092" | cut -d: -f2 | cut -d- -f1)

if [ -n "$KAFKA_PORT_MAPPED" ]; then
    echo "Kafka port is mapped to localhost:$KAFKA_PORT_MAPPED"
    echo "You can use: export KAFKA_BOOTSTRAP_SERVERS=localhost:$KAFKA_PORT_MAPPED"
else
    echo "Kafka port is NOT mapped to localhost"
    echo "You must use Kafka IP: $KAFKA_IP:9092"
fi

echo ""
echo "=== Verify Connection ==="
echo "After restarting Spring Boot, check logs for:"
echo "  'Published message to Kafka' (success)"
echo "  'UnknownHostException' or 'Connection refused' (failure)"

