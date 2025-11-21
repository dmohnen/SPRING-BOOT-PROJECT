#!/bin/bash
# Use Flink REST API instead of SQL Client to avoid connection issues

echo "=== Using Flink REST API ==="
echo ""

# Create a session
echo "1. Creating session..."
SESSION_RESPONSE=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{"sessionName": "rest-api-session-'$(date +%s)'"}')

# Try to extract sessionHandle (correct field name for Flink 1.17+)
SESSION_ID=$(echo $SESSION_RESPONSE | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    # Flink 1.17+ uses 'sessionHandle'
    session_id = data.get('sessionHandle', '')
    if not session_id:
        # Try alternative field names
        session_id = data.get('session_handle', '')
    print(session_id)
except Exception as e:
    print('')
" 2>/dev/null)

if [ -z "$SESSION_ID" ]; then
    echo "   Error: Could not create session or extract session ID"
    echo "   Response: $SESSION_RESPONSE"
    echo ""
    echo "   Trying to extract manually..."
    # Fallback: try to extract any UUID-like string
    SESSION_ID=$(echo $SESSION_RESPONSE | grep -oE '[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}' | head -1)
    if [ -z "$SESSION_ID" ]; then
        exit 1
    fi
    echo "   Extracted session ID: $SESSION_ID"
fi

echo "   Session created: $SESSION_ID"
echo ""

# Execute query
QUERY="${1:-SELECT 'hello world';}"
echo "2. Executing query: $QUERY"
echo ""

RESULT=$(curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d "{\"statement\": \"$QUERY\"}")

echo "Result:"
echo "$RESULT" | python3 -m json.tool 2>/dev/null || echo "$RESULT"
echo ""

echo "Session ID: $SESSION_ID"
echo "Keep this for follow-up queries"

