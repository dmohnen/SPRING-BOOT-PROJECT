# Flink SQL Gateway Guide - Querying Kafka Topics

This guide shows how to use Flink SQL Gateway to read and query the `user-actions` Kafka topic.

## Prerequisites

- Flink SQL Gateway running on `http://localhost:8083`
- Kafka running with topic `user-actions` on `localhost:9092`
- Kafka topic contains JSON messages with structure: `{user, actions, timestamp}`
- **Kafka connector JAR** must be available in Flink's lib directory

### Check if Kafka Connector is Available

```bash
# Check for Kafka connector
podman exec sql-gateway ls /opt/flink/lib/ | grep -i kafka

# If not found, you may need to download and add it:
# Download from: https://repo.maven.apache.org/maven2/org/apache/flink/flink-sql-connector-kafka/
# Then copy to container:
# podman cp flink-sql-connector-kafka-*.jar sql-gateway:/opt/flink/lib/
```

## Method 1: Using Flink SQL Client (Recommended)

### Connect to SQL Gateway

```bash
# Connect to SQL Gateway using Flink SQL Client
podman exec -it sql-gateway ./bin/sql-client.sh embedded

# Or if using the newer gateway mode
podman exec -it sql-gateway ./bin/sql-client.sh gateway -e http://localhost:8083
```

### Create Kafka Table

```sql
-- Create a table that reads from Kafka topic
-- Note: 'user' is a reserved keyword, so it must be quoted with backticks
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT,
    proctime AS PROCTIME(),
    rowtime AS TO_TIMESTAMP_LTZ(`timestamp`, 3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json',
    'json.fail-on-missing-field' = 'false',
    'json.ignore-parse-errors' = 'true',
    'scan.startup.mode' = 'earliest-offset'
);
```

**Note:** If Flink containers can't resolve "kafka" hostname, use `localhost:9092` instead:
```sql
'properties.bootstrap.servers' = 'host.docker.internal:9092',
-- OR if running in same network:
'properties.bootstrap.servers' = 'kafka:9092',
```

### Query Examples

```sql
-- View all messages
SELECT * FROM user_actions;

-- Count messages per user
SELECT `user`, COUNT(*) as message_count
FROM user_actions
GROUP BY `user`;

-- Find users with most actions
SELECT 
    `user`,
    actions,
    `timestamp`,
    CARDINALITY(actions) as action_count
FROM user_actions
ORDER BY action_count DESC;

-- Filter by specific users
SELECT * FROM user_actions
WHERE `user` IN ('alice', 'bob');

-- Time-based queries (using rowtime)
SELECT 
    `user`,
    actions,
    FROM_UNIXTIME(`timestamp` / 1000) as event_time
FROM user_actions
WHERE `timestamp` > UNIX_TIMESTAMP() * 1000 - 3600000; -- Last hour

-- Unnest actions array to see individual actions
SELECT 
    `user`,
    action,
    `timestamp`
FROM user_actions,
    UNNEST(actions) AS t(action);

-- Count actions by type
SELECT 
    action,
    COUNT(*) as count
FROM (
    SELECT `user`, UNNEST(actions) as action, `timestamp`
    FROM user_actions
)
GROUP BY action
ORDER BY count DESC;

-- Recent messages (last 100)
SELECT * FROM user_actions
ORDER BY `timestamp` DESC
LIMIT 100;
```

## Method 2: Using REST API

### Create a Session

```bash
# Create a new session
SESSION_ID=$(curl -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{
    "session_name": "kafka-query-session"
  }' | jq -r '.session_handle')

echo "Session ID: $SESSION_ID"
```

### Submit SQL Statements via REST API

```bash
# Create the Kafka table
curl -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{
    "statement": "CREATE TABLE user_actions (\`user\` STRING, actions ARRAY<STRING>, \`timestamp\` BIGINT, proctime AS PROCTIME(), rowtime AS TO_TIMESTAMP_LTZ(\`timestamp\`, 3)) WITH (\047connector\047 = \047kafka\047, \047topic\047 = \047user-actions\047, \047properties.bootstrap.servers\047 = \047kafka:9092\047, \047properties.group.id\047 = \047flink-sql-consumer\047, \047format\047 = \047json\047, \047json.fail-on-missing-field\047 = \047false\047, \047json.ignore-parse-errors\047 = \047true\047, \047scan.startup.mode\047 = \047earliest-offset\047)"
  }'
```

### Query Data

```bash
# Query: Count messages per user
curl -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{
    "statement": "SELECT \`user\`, COUNT(*) as message_count FROM user_actions GROUP BY \`user\`"
  }'
```

## Method 3: Using Python/HTTP Client

Create a simple Python script to interact with SQL Gateway:

```python
import requests
import json

BASE_URL = "http://localhost:8083/v1"

# Create session
response = requests.post(f"{BASE_URL}/sessions", json={"session_name": "kafka-session"})
session_id = response.json()["session_handle"]
print(f"Session ID: {session_id}")

# Create table
create_table_sql = """
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT,
    proctime AS PROCTIME(),
    rowtime AS TO_TIMESTAMP_LTZ(`timestamp`, 3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json',
    'json.fail-on-missing-field' = 'false',
    'json.ignore-parse-errors' = 'true',
    'scan.startup.mode' = 'earliest-offset'
)
"""

response = requests.post(
    f"{BASE_URL}/sessions/{session_id}/statements",
    json={"statement": create_table_sql}
)
print(f"Create table: {response.json()}")

# Query data
query = "SELECT `user`, COUNT(*) as count FROM user_actions GROUP BY `user`"
response = requests.post(
    f"{BASE_URL}/sessions/{session_id}/statements",
    json={"statement": query}
)
print(f"Query result: {response.json()}")
```

## Troubleshooting

### Kafka Connection Issues

If Flink can't connect to Kafka:

1. **Check if Flink containers can reach Kafka:**
   ```bash
   podman exec -it sql-gateway ping -c 2 kafka
   ```

2. **Use host.docker.internal or actual IP:**
   ```sql
   'properties.bootstrap.servers' = 'host.docker.internal:9092'
   ```

3. **Check Kafka is accessible from Flink network:**
   ```bash
   podman network ls
   podman inspect <network-name> | grep -A 10 kafka
   ```

### JSON Parsing Errors

If you get JSON parsing errors:

1. **Enable error tolerance:**
   ```sql
   'json.ignore-parse-errors' = 'true'
   ```

2. **Check actual message format:**
   ```bash
   podman exec -it kafka kafka-console-consumer --bootstrap-server localhost:9092 --topic user-actions --from-beginning --max-messages 1
   ```

### View Flink Logs

```bash
# SQL Gateway logs
podman logs sql-gateway

# Job Manager logs
podman logs flink-jobmanager

# Task Manager logs
podman logs flink-taskmanager-1
```

## Advanced Queries

### Windowed Aggregations

```sql
-- Count messages per user in 1-minute windows
SELECT 
    `user`,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    COUNT(*) as message_count
FROM user_actions
GROUP BY `user`, TUMBLE(rowtime, INTERVAL '1' MINUTE);
```

### Pattern Matching

```sql
-- Find users who performed specific action sequences
SELECT * FROM user_actions
WHERE array_contains(actions, 'login');
```

### Join with Lookup Table

```sql
-- Create a lookup table (example)
CREATE TABLE user_profiles (
    user_name STRING,
    department STRING,
    PRIMARY KEY (user_name) NOT ENFORCED
) WITH (
    'connector' = 'values',
    'data-id' = 'user-data'
);

-- Join with Kafka stream
SELECT 
    ua.`user`,
    up.department,
    ua.actions,
    ua.timestamp
FROM user_actions ua
LEFT JOIN user_profiles FOR SYSTEM_TIME AS OF ua.proctime AS up
ON ua.`user` = up.user_name;
```

## Useful Commands

```bash
# List all tables
SHOW TABLES;

# Describe table structure
DESCRIBE user_actions;

# Show running queries
SHOW QUERIES;

# Cancel a query
CANCEL QUERY '<query-id>';
```

