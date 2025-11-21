#!/bin/bash
# Helper script to run Flink SQL queries

QUERY="${1:-SELECT * FROM user_actions LIMIT 10;}"

echo "=== Running Flink SQL Query ==="
echo ""
echo "Query: $QUERY"
echo ""

# Check if SQL Gateway is running
if ! curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "Error: Flink SQL Gateway is not running on http://localhost:8083"
    exit 1
fi

echo "Choose execution method:"
echo "1. SQL Client (interactive)"
echo "2. REST API (one-time execution)"
read -p "Enter choice [1-2]: " choice

case $choice in
    1)
        echo ""
        echo "Starting SQL Client..."
        echo "Once connected, you can run:"
        echo "  $QUERY"
        echo ""
        podman exec -it sql-gateway /opt/flink/bin/sql-client.sh embedded
        ;;
    2)
        echo ""
        echo "Creating session and executing query via REST API..."
        
        # Create session
        SESSION_RESPONSE=$(curl -s -X POST http://localhost:8083/v1/sessions \
          -H "Content-Type: application/json" \
          -d '{"session_name": "query-session-'$(date +%s)'"}')
        
        SESSION_ID=$(echo $SESSION_RESPONSE | python3 -c "import sys, json; print(json.load(sys.stdin).get('session_handle', ''))" 2>/dev/null || \
                     echo $SESSION_RESPONSE | grep -o '"session_handle":"[^"]*' | cut -d'"' -f4)
        
        if [ -z "$SESSION_ID" ]; then
            echo "Error: Could not create session"
            echo "Response: $SESSION_RESPONSE"
            exit 1
        fi
        
        echo "Session created: $SESSION_ID"
        echo ""
        echo "Executing query..."
        
        # Execute query
        RESULT=$(curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
          -H "Content-Type: application/json" \
          -d "{\"statement\": \"$QUERY\"}")
        
        echo "Result:"
        echo "$RESULT" | python3 -m json.tool 2>/dev/null || echo "$RESULT"
        echo ""
        echo "Session ID: $SESSION_ID (keep this for follow-up queries)"
        ;;
    *)
        echo "Invalid choice"
        exit 1
        ;;
esac

