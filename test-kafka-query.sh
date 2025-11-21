#!/bin/bash
# Test Kafka query with proper Flink SQL syntax

echo "=== Testing Kafka Query in Flink SQL ==="
echo ""

# Method 1: Create view and query
echo "Method 1: Using CREATE VIEW"
echo ""
SESSION_ID=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{"sessionName": "kafka-test-'$(date +%s)'"}' | \
  python3 -c "import sys, json; print(json.load(sys.stdin).get('sessionHandle', ''))" 2>/dev/null)

if [ -z "$SESSION_ID" ]; then
    echo "Error: Could not create session"
    exit 1
fi

echo "Session ID: $SESSION_ID"
echo ""

# Set runtime mode
echo "1. Setting runtime mode to streaming..."
curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "SET '\''execution.runtime-mode'\'' = '\''streaming'\'';"}' | \
  python3 -c "import sys, json; print('Status:', json.load(sys.stdin).get('operationHandle', 'OK'))" 2>/dev/null

sleep 2

# Create view
echo "2. Creating view..."
curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "CREATE VIEW user_actions_view AS SELECT * FROM user_actions;"}' | \
  python3 -c "import sys, json; op = json.load(sys.stdin).get('operationHandle', ''); print('Operation:', op if op else 'OK')" 2>/dev/null

sleep 2

# Query view
echo "3. Querying view (with LIMIT)..."
RESULT=$(curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "SELECT * FROM user_actions_view LIMIT 10;"}')

OPERATION_ID=$(echo "$RESULT" | python3 -c "import sys, json; print(json.load(sys.stdin).get('operationHandle', ''))" 2>/dev/null)

if [ -n "$OPERATION_ID" ]; then
    echo "Query submitted. Operation ID: $OPERATION_ID"
    echo ""
    echo "To get results, check:"
    echo "  curl -s \"http://localhost:8083/v1/sessions/$SESSION_ID/operations/$OPERATION_ID/result/0\""
else
    echo "Error submitting query:"
    echo "$RESULT" | python3 -m json.tool 2>/dev/null || echo "$RESULT"
fi

echo ""
echo "=== Done ==="
echo ""
echo "Session ID: $SESSION_ID (keep for follow-up queries)"

