#!/bin/bash
# Test Flink query execution end-to-end

echo "=== Testing Flink Query Execution ==="
echo ""

echo "1. Creating session..."
SESSION_RESPONSE=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{"sessionName": "test-session-'$(date +%s)'"}')

SESSION_ID=$(echo $SESSION_RESPONSE | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    print(data.get('sessionHandle', ''))
except:
    print('')
" 2>/dev/null)

if [ -z "$SESSION_ID" ]; then
    echo "   ✗ Failed to create session"
    echo "   Response: $SESSION_RESPONSE"
    exit 1
fi

echo "   ✓ Session created: $SESSION_ID"
echo ""

echo "2. Executing query: SELECT 'hello world';"
OPERATION_RESPONSE=$(curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "SELECT '\''hello world'\''"}')

OPERATION_HANDLE=$(echo $OPERATION_RESPONSE | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    print(data.get('operationHandle', ''))
except:
    print('')
" 2>/dev/null)

if [ -z "$OPERATION_HANDLE" ]; then
    echo "   ✗ Failed to create operation"
    echo "   Response: $OPERATION_RESPONSE"
    exit 1
fi

echo "   ✓ Operation created: $OPERATION_HANDLE"
echo ""

echo "3. Checking operation status..."
sleep 2

STATUS_RESPONSE=$(curl -s -X GET "http://localhost:8083/v1/sessions/$SESSION_ID/operations/$OPERATION_HANDLE/status" 2>/dev/null)

echo "   Status response:"
echo "$STATUS_RESPONSE" | python3 -m json.tool 2>/dev/null || echo "$STATUS_RESPONSE"
echo ""

echo "4. Checking for errors in SQL Gateway logs..."
ERRORS=$(podman logs sql-gateway --tail 100 2>&1 | grep -i -E "error|exception|connection refused" | tail -5)
if [ -n "$ERRORS" ]; then
    echo "   ⚠ Found errors:"
    echo "$ERRORS"
else
    echo "   ✓ No recent errors in logs"
fi

echo ""
echo "=== Test Complete ==="
echo ""
echo "If you see connection refused errors, the SQL Gateway can't reach the Job Manager."
echo "Try: ./fix-sql-gateway-connection.sh"

