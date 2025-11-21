#!/bin/bash
# Run a Flink SQL query that writes results to Kafka

set -e

echo "=== Running Query to Kafka ==="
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

# Read SQL file or use default query
SQL_FILE=${1:-flink-query-to-kafka-simple.sql}

if [ ! -f "$SQL_FILE" ]; then
    echo "Error: SQL file not found: $SQL_FILE"
    echo ""
    echo "Available files:"
    ls -1 *.sql 2>/dev/null | grep -E "kafka|query" || echo "  No matching SQL files found"
    exit 1
fi

echo "2. Reading SQL from: $SQL_FILE"
echo ""

# Execute SQL statements
while IFS= read -r line || [ -n "$line" ]; do
    # Skip comments and empty lines
    if [[ "$line" =~ ^[[:space:]]*-- ]] || [[ -z "${line// }" ]]; then
        continue
    fi
    
    # Remove trailing semicolon for REST API
    STATEMENT=$(echo "$line" | sed 's/;$//')
    
    if [ -n "$STATEMENT" ]; then
        echo "Executing: $STATEMENT"
        echo ""
        
        RESPONSE=$(curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_HANDLE/statements" \
          -H "Content-Type: application/json" \
          -d "{\"statement\": \"$STATEMENT\"}")
        
        # Check for errors
        if echo "$RESPONSE" | grep -qi "error\|exception"; then
            echo "   ⚠ Error:"
            echo "$RESPONSE" | python3 -m json.tool 2>/dev/null || echo "$RESPONSE"
            echo ""
        else
            OPERATION_HANDLE=$(echo "$RESPONSE" | python3 -c \
              "import sys, json; print(json.load(sys.stdin).get('operationHandle', ''))" 2>/dev/null)
            
            if [ -n "$OPERATION_HANDLE" ]; then
                echo "   ✓ Statement executed (operation: $OPERATION_HANDLE)"
            fi
        fi
        echo ""
    fi
done < "$SQL_FILE"

echo "3. Query is now running and writing to Kafka!"
echo ""
echo "To check results:"
echo "  podman exec kafka kafka-console-consumer --bootstrap-server localhost:9092 --topic query-results --from-beginning"
echo ""
echo "Session handle: $SESSION_HANDLE"
echo "Keep this session running for the query to continue processing."
echo ""
echo "To stop:"
echo "  curl -X DELETE http://localhost:8083/v1/sessions/$SESSION_HANDLE"

