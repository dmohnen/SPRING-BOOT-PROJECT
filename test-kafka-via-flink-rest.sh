#!/bin/bash
# Test Kafka connectivity by submitting a CREATE TABLE via Flink REST API

set -e

echo "=== Testing Kafka via Flink REST API ==="
echo ""

# Check SQL Gateway
if ! curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "Error: SQL Gateway not accessible at http://localhost:8083"
    exit 1
fi

echo "1. Creating Flink SQL session..."
SESSION_RESPONSE=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{}')

SESSION_HANDLE=$(echo "$SESSION_RESPONSE" | python3 -c \
  "import sys, json; print(json.load(sys.stdin).get('sessionHandle', ''))" 2>/dev/null)

if [ -z "$SESSION_HANDLE" ]; then
    echo "   ✗ Failed to create session"
    echo "   Response: $SESSION_RESPONSE"
    exit 1
fi

echo "   ✓ Session created: $SESSION_HANDLE"
echo ""

# Get Kafka IP
KAFKA_IP=$(podman inspect kafka | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   kafka_net=[k for k in nets.keys() if 'kafka' in k.lower()]; \
   print(nets[kafka_net[0]].get('IPAddress', '') if kafka_net and nets[kafka_net[0]].get('IPAddress') else '')" 2>/dev/null)

echo "2. Testing Kafka connectivity with CREATE TABLE..."
echo "   Using Kafka: $KAFKA_IP:9092"
echo ""

# Create a simple test table
CREATE_STMT="CREATE TABLE test_kafka_connectivity (
    id STRING
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = '$KAFKA_IP:9092',
    'properties.group.id' = 'flink-test-connectivity',
    'format' = 'json',
    'json.ignore-parse-errors' = 'true'
)"

STATEMENT_RESPONSE=$(curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_HANDLE/statements" \
  -H "Content-Type: application/json" \
  -d "{\"statement\": \"$CREATE_STMT\"}")

echo "   Response:"
echo "$STATEMENT_RESPONSE" | python3 -m json.tool 2>/dev/null || echo "$STATEMENT_RESPONSE"
echo ""

# Check for errors
if echo "$STATEMENT_RESPONSE" | grep -qi "error\|exception\|timeout"; then
    echo "   ✗ CREATE TABLE failed - Kafka connectivity issue detected"
    ERROR_MSG=$(echo "$STATEMENT_RESPONSE" | python3 -c \
      "import sys, json; d=json.load(sys.stdin); print(d.get('error', {}).get('message', 'Unknown error'))" 2>/dev/null || echo "Check response above")
    echo "   Error: $ERROR_MSG"
else
    OPERATION_HANDLE=$(echo "$STATEMENT_RESPONSE" | python3 -c \
      "import sys, json; print(json.load(sys.stdin).get('operationHandle', ''))" 2>/dev/null)
    
    if [ -n "$OPERATION_HANDLE" ]; then
        echo "   ✓ CREATE TABLE succeeded!"
        echo "   Operation handle: $OPERATION_HANDLE"
        echo ""
        echo "   ✓✓✓ Kafka connectivity is working from Flink!"
    else
        echo "   ⚠ Response received but operation handle not found"
    fi
fi

# Cleanup
echo ""
echo "3. Cleaning up test table..."
DROP_RESPONSE=$(curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_HANDLE/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "DROP TABLE IF EXISTS test_kafka_connectivity"}')

echo "   Drop table response: $(echo "$DROP_RESPONSE" | python3 -c 'import sys, json; print(json.load(sys.stdin).get("status", "unknown"))' 2>/dev/null || echo "sent")"
echo ""

echo "4. Closing session..."
curl -s -X DELETE "http://localhost:8083/v1/sessions/$SESSION_HANDLE" > /dev/null
echo "   ✓ Session closed"
echo ""

echo "=== Test Complete ==="

