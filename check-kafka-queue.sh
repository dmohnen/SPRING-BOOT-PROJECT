#!/bin/bash
# Quick script to check Kafka queue depth for user-actions topic

KAFKA_CONTAINER="kafka"
TOPIC="user-actions"
BOOTSTRAP_SERVER="localhost:9092"

echo "=== Kafka Queue Depth Check for topic: $TOPIC ==="
echo ""

# Check if container is running
if ! podman ps --format "{{.Names}}" | grep -q "^${KAFKA_CONTAINER}$"; then
    echo "Error: Kafka container '$KAFKA_CONTAINER' is not running"
    echo "Run: podman ps to see available containers"
    exit 1
fi

echo "1. Topic Information:"
podman exec $KAFKA_CONTAINER kafka-topics --bootstrap-server $BOOTSTRAP_SERVER --describe --topic $TOPIC 2>/dev/null || echo "Topic not found or error accessing Kafka"

echo ""
echo "2. Consumer Groups and Lag:"
podman exec $KAFKA_CONTAINER kafka-consumer-groups --bootstrap-server $BOOTSTRAP_SERVER --all-groups --describe 2>/dev/null | grep -A 10 "$TOPIC" || echo "No consumer groups found for this topic"

echo ""
echo "3. Get Partition Offsets (using kafka-run-class):"
# Try to find the kafka-run-class script
if podman exec $KAFKA_CONTAINER sh -c "command -v kafka-run-class >/dev/null 2>&1" 2>/dev/null; then
    podman exec $KAFKA_CONTAINER kafka-run-class kafka.tools.GetOffsetShell --broker-list $BOOTSTRAP_SERVER --topic $TOPIC --time -1 2>/dev/null || echo "Error getting offsets"
else
    echo "   Using kafka-console-consumer to check offsets..."
    echo "   (Run: podman exec $KAFKA_CONTAINER kafka-console-consumer --bootstrap-server $BOOTSTRAP_SERVER --topic $TOPIC --from-beginning --max-messages 1 --timeout-ms 1000 2>&1 | head -1)"
fi

echo ""
echo "4. Quick Message Count (approximate):"
# Try different methods to get offsets
if podman exec $KAFKA_CONTAINER sh -c "command -v kafka-run-class >/dev/null 2>&1" 2>/dev/null; then
    LATEST=$(podman exec $KAFKA_CONTAINER kafka-run-class kafka.tools.GetOffsetShell --broker-list $BOOTSTRAP_SERVER --topic $TOPIC --time -1 2>/dev/null | awk -F: '{sum += $3} END {print sum}')
    EARLIEST=$(podman exec $KAFKA_CONTAINER kafka-run-class kafka.tools.GetOffsetShell --broker-list $BOOTSTRAP_SERVER --topic $TOPIC --time -2 2>/dev/null | awk -F: '{sum += $3} END {print sum}')
else
    LATEST=""
    EARLIEST=""
fi

if [ -n "$LATEST" ] && [ -n "$EARLIEST" ]; then
    QUEUE_DEPTH=$((LATEST - EARLIEST))
    echo "   Latest offset: $LATEST"
    echo "   Earliest offset: $EARLIEST"
    echo "   Queue depth: $QUEUE_DEPTH messages"
else
    echo "   Could not calculate message count"
fi

