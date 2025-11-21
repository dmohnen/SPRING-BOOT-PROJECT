# Flink SQL Query Examples

## Running Queries

### Method 1: SQL Client (Recommended for Interactive Use)

```bash
# Connect to SQL Client
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh embedded

# Then run your queries:
SELECT * FROM user_actions LIMIT 10;
SELECT `user`, COUNT(*) as count FROM user_actions GROUP BY `user`;
```

### Method 2: REST API

```bash
# Create a session
SESSION_ID=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{"session_name": "my-session"}' | \
  python3 -c "import sys, json; print(json.load(sys.stdin)['session_handle'])")

# Execute query
curl -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "SELECT * FROM user_actions LIMIT 10"}'
```

### Method 3: Using the Helper Script

```bash
./run-flink-query.sh "SELECT * FROM user_actions LIMIT 10"
```

## Query Examples

### Basic Queries

```sql
-- View all messages (limit to first 10)
SELECT * FROM user_actions LIMIT 10;

-- Count total messages
SELECT COUNT(*) as total_messages FROM user_actions;

-- View recent messages
SELECT * FROM user_actions 
ORDER BY `timestamp` DESC 
LIMIT 20;
```

### Aggregations

```sql
-- Count messages per user
SELECT 
    `user`, 
    COUNT(*) as message_count
FROM user_actions
GROUP BY `user`
ORDER BY message_count DESC;

-- Average number of actions per message per user
SELECT 
    `user`,
    COUNT(*) as message_count,
    AVG(CAST(CARDINALITY(actions) AS DOUBLE)) as avg_actions_per_message
FROM user_actions
GROUP BY `user`
ORDER BY avg_actions_per_message DESC;
```

### Filtering

```sql
-- Filter by specific users
SELECT * FROM user_actions
WHERE `user` IN ('alice', 'bob', 'charlie');

-- Find users who performed specific actions
SELECT DISTINCT `user`
FROM user_actions
WHERE array_contains(actions, 'login');

-- Recent messages (last hour)
SELECT 
    `user`,
    actions,
    FROM_UNIXTIME(`timestamp` / 1000) as event_time
FROM user_actions
WHERE `timestamp` > UNIX_TIMESTAMP() * 1000 - 3600000
ORDER BY `timestamp` DESC;
```

### Array Operations

```sql
-- Unnest actions array to see individual actions
SELECT 
    `user`,
    action,
    FROM_UNIXTIME(`timestamp` / 1000) as event_time
FROM user_actions,
    UNNEST(actions) AS t(action)
ORDER BY `timestamp` DESC
LIMIT 50;

-- Count actions by type (most common actions)
SELECT 
    action,
    COUNT(*) as count
FROM (
    SELECT `user`, UNNEST(actions) as action, `timestamp`
    FROM user_actions
)
GROUP BY action
ORDER BY count DESC;
```

### Windowed Aggregations

```sql
-- Count messages per user in 1-minute windows
SELECT 
    `user`,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    COUNT(*) as message_count
FROM user_actions
GROUP BY `user`, TUMBLE(rowtime, INTERVAL '1' MINUTE)
ORDER BY window_start DESC, message_count DESC;
```

### Time-based Queries

```sql
-- Messages with formatted timestamps
SELECT 
    `user`,
    actions,
    FROM_UNIXTIME(`timestamp` / 1000) as event_time,
    `timestamp`
FROM user_actions
ORDER BY `timestamp` DESC
LIMIT 20;

-- Find users with most actions (by array size)
SELECT 
    `user`,
    actions,
    `timestamp`,
    CARDINALITY(actions) as action_count
FROM user_actions
ORDER BY action_count DESC
LIMIT 10;
```

## Troubleshooting

### "Table not found" Error

Make sure you've created the table first:

```sql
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

### Query Takes Too Long

- Add `LIMIT` to your queries
- Use more specific WHERE clauses
- Check if Kafka has messages: `./check-kafka-queue.sh`

### No Results Returned

- Check if there are messages in Kafka: `./check-kafka-queue.sh`
- Verify the table is reading from the correct topic
- Check Flink job status: `curl http://localhost:8081/jobs`

## Tips

1. **Always use LIMIT** for exploratory queries to avoid processing too much data
2. **Use backticks** for reserved keywords like `user` and `timestamp`
3. **Check job status** if queries seem stuck: `curl http://localhost:8081/jobs`
4. **Monitor Flink UI** at http://localhost:8081 for job execution details

