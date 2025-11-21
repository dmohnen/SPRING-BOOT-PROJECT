#!/bin/bash
# Quick script to query Kafka topic using Flink SQL Gateway

echo "=== Flink SQL Gateway - Kafka Query Helper ==="
echo ""

# Check if SQL Gateway is running
if ! curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "Error: Flink SQL Gateway is not running on http://localhost:8083"
    echo "Check with: podman ps | grep sql-gateway"
    exit 1
fi

echo "SQL Gateway is running!"
echo ""
echo "Choose an option:"
echo "1. Connect to SQL Client (interactive)"
echo "2. Create table via REST API"
echo "3. Query via REST API"
echo "4. Show example SQL statements"
read -p "Enter choice [1-4]: " choice

case $choice in
    1)
        echo ""
        echo "Connecting to Flink SQL Client..."
        echo "Once connected, you can run SQL commands."
        echo ""
        echo "Example commands to run:"
        echo "  CREATE TABLE user_actions (...);"
        echo "  SELECT * FROM user_actions;"
        echo ""
        podman exec -it sql-gateway /opt/flink/bin/sql-client.sh embedded
        ;;
    2)
        echo ""
        echo "Creating session and table via REST API..."
        
        # Create session
        SESSION_RESPONSE=$(curl -s -X POST http://localhost:8083/v1/sessions \
          -H "Content-Type: application/json" \
          -d '{"session_name": "kafka-query-session"}')
        
        SESSION_ID=$(echo $SESSION_RESPONSE | grep -o '"session_handle":"[^"]*' | cut -d'"' -f4)
        
        if [ -z "$SESSION_ID" ]; then
            echo "Error: Could not create session"
            echo "Response: $SESSION_RESPONSE"
            exit 1
        fi
        
        echo "Session created: $SESSION_ID"
        echo ""
        
        # Create table
        CREATE_TABLE_SQL="CREATE TABLE user_actions (
    \`user\` STRING,
    actions ARRAY<STRING>,
    \`timestamp\` BIGINT,
    proctime AS PROCTIME(),
    rowtime AS TO_TIMESTAMP_LTZ(\`timestamp\`, 3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json',
    'json.fail-on-missing-field' = 'false',
    'json.ignore-parse-errors' = 'true',
    'scan.startup.mode' = 'earliest-offset'
)"
        
        echo "Creating table..."
        RESULT=$(curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
          -H "Content-Type: application/json" \
          -d "{\"statement\": \"$CREATE_TABLE_SQL\"}")
        
        echo "Result: $RESULT"
        echo ""
        echo "Session ID saved. Use this for queries: $SESSION_ID"
        ;;
    3)
        read -p "Enter session ID (or press Enter to create new): " SESSION_ID
        
        if [ -z "$SESSION_ID" ]; then
            SESSION_RESPONSE=$(curl -s -X POST http://localhost:8083/v1/sessions \
              -H "Content-Type: application/json" \
              -d '{"session_name": "kafka-query-session"}')
            SESSION_ID=$(echo $SESSION_RESPONSE | grep -o '"session_handle":"[^"]*' | cut -d'"' -f4)
            echo "Created new session: $SESSION_ID"
        fi
        
        echo ""
        echo "Enter SQL query (or 'exit' to quit):"
        while true; do
            read -p "SQL> " query
            if [ "$query" = "exit" ]; then
                break
            fi
            
            RESULT=$(curl -s -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
              -H "Content-Type: application/json" \
              -d "{\"statement\": \"$query\"}")
            
            echo "$RESULT" | jq '.' 2>/dev/null || echo "$RESULT"
            echo ""
        done
        ;;
    4)
        echo ""
        echo "=== Example SQL Statements ==="
        echo ""
        echo "1. Create Kafka table:"
        echo "CREATE TABLE user_actions ("
        echo "    \`user\` STRING,"
        echo "    actions ARRAY<STRING>,"
        echo "    \`timestamp\` BIGINT,"
        echo "    proctime AS PROCTIME(),"
        echo "    rowtime AS TO_TIMESTAMP_LTZ(\`timestamp\`, 3)"
        echo ") WITH ("
        echo "    'connector' = 'kafka',"
        echo "    'topic' = 'user-actions',"
        echo "    'properties.bootstrap.servers' = 'kafka:9092',"
        echo "    'properties.group.id' = 'flink-sql-consumer',"
        echo "    'format' = 'json',"
        echo "    'json.fail-on-missing-field' = 'false',"
        echo "    'json.ignore-parse-errors' = 'true',"
        echo "    'scan.startup.mode' = 'earliest-offset'"
        echo ");"
        echo ""
        echo "2. Query all messages:"
        echo "SELECT * FROM user_actions;"
        echo ""
        echo "3. Count messages per user:"
        echo "SELECT \`user\`, COUNT(*) as count FROM user_actions GROUP BY \`user\`;"
        echo ""
        echo "4. Find users with most actions:"
        echo "SELECT \`user\`, actions, CARDINALITY(actions) as action_count"
        echo "FROM user_actions"
        echo "ORDER BY action_count DESC;"
        echo ""
        echo "5. Unnest actions array:"
        echo "SELECT \`user\`, action, \`timestamp\`"
        echo "FROM user_actions, UNNEST(actions) AS t(action);"
        echo ""
        ;;
    *)
        echo "Invalid choice"
        exit 1
        ;;
esac

