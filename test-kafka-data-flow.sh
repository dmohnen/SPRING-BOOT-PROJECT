#!/bin/bash
# Test end-to-end data flow: Spring Boot -> Kafka -> Flink

set -e

echo "=== Testing Kafka Data Flow ==="
echo ""

# Step 1: Check Kafka topic
echo "1. Checking Kafka topic status..."
OFFSET=$(podman exec kafka kafka-run-class kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions 2>&1 | awk -F: '{print $3}')
echo "   Current offset: $OFFSET"
echo ""

# Step 2: Send test message
echo "2. Sending test message to Kafka..."
TEST_MSG='{"user":"test-user-'$(date +%s)'","actions":["action1","action2"],"timestamp":'$(date +%s000)'}'
echo "$TEST_MSG" | podman exec -i kafka kafka-console-producer --bootstrap-server localhost:9092 --topic user-actions 2>&1
echo "   ✓ Test message sent"
echo ""

# Step 3: Wait and check offset
echo "3. Waiting 2 seconds and checking offset..."
sleep 2
NEW_OFFSET=$(podman exec kafka kafka-run-class kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions 2>&1 | awk -F: '{print $3}')
echo "   New offset: $NEW_OFFSET"
echo ""

if [ "$NEW_OFFSET" -gt "$OFFSET" ]; then
    echo "   ✓✓✓ Messages are being written to Kafka!"
    echo ""
    echo "4. Consuming test message..."
    podman exec kafka kafka-console-consumer --bootstrap-server localhost:9092 --topic user-actions --from-beginning --max-messages 1 --timeout-ms 5000 2>&1 | grep -v "Processed" | head -1
    echo ""
else
    echo "   ⚠ No new messages detected"
    echo "   Check Spring Boot app is publishing messages"
fi

echo ""
echo "=== Next Steps ==="
echo ""
echo "If messages are in Kafka but Flink query returns no data:"
echo "  1. Use 'latest-offset' to read new messages (already set in CREATE TABLE)"
echo "  2. Make sure you're running a streaming query (not batch)"
echo "  3. Wait a few seconds for Flink to consume messages"
echo ""
echo "To query with Flink:"
echo "  ./test-kafka-via-flink-rest.sh"
echo ""

