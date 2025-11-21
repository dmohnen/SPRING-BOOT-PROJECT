# Creating Kafka Records from Queries

This guide shows how to use Flink SQL to query data and write results to Kafka topics.

## Overview

Flink SQL allows you to:
1. **Read** from a source (Kafka topic, database, etc.)
2. **Transform** the data with SQL queries
3. **Write** results to a Kafka topic

## Quick Start

### Simple Example

```sql
-- 1. Create source table (read from Kafka)
CREATE TABLE source_table (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- 2. Create sink table (write to Kafka)
CREATE TABLE sink_table (
    `user` STRING,
    action_count INT
) WITH (
    'connector' = 'kafka',
    'topic' = 'query-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- 3. Query and write to Kafka
INSERT INTO sink_table
SELECT `user`, CARDINALITY(actions) as action_count
FROM source_table;
```

## Examples

### Example 1: Transform Data

Transform user actions and write to a new topic:

```sql
CREATE TABLE processed_actions (
    `user` STRING,
    action_count INT,
    first_action STRING,
    processed_at TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'processed-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

INSERT INTO processed_actions
SELECT 
    `user`,
    CARDINALITY(actions) as action_count,
    actions[1] as first_action,
    CURRENT_TIMESTAMP as processed_at
FROM user_actions_source;
```

### Example 2: Aggregate and Window

Aggregate data in time windows:

```sql
CREATE TABLE user_summaries (
    `user` STRING,
    total_actions INT,
    window_start TIMESTAMP(3),
    window_end TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-summaries',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

INSERT INTO user_summaries
SELECT 
    `user`,
    COUNT(*) as total_actions,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    TUMBLE_END(rowtime, INTERVAL '1' MINUTE) as window_end
FROM user_actions_source
GROUP BY `user`, TUMBLE(rowtime, INTERVAL '1' MINUTE);
```

### Example 3: Filter Data

Filter and write only high-activity users:

```sql
CREATE TABLE high_activity (
    `user` STRING,
    activity_level STRING,
    action_list STRING
) WITH (
    'connector' = 'kafka',
    'topic' = 'high-activity',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

INSERT INTO high_activity
SELECT 
    `user`,
    CASE 
        WHEN CARDINALITY(actions) >= 5 THEN 'very_high'
        WHEN CARDINALITY(actions) >= 3 THEN 'high'
        ELSE 'medium'
    END as activity_level,
    ARRAY_JOIN(actions, ',') as action_list
FROM user_actions_source
WHERE CARDINALITY(actions) >= 3;
```

## Running Queries

### Method 1: Using Script

```bash
./run-query-to-kafka.sh flink-query-to-kafka-simple.sql
```

### Method 2: Using REST API

```bash
# Create session
SESSION=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{}' | python3 -c "import sys, json; print(json.load(sys.stdin).get('sessionHandle', ''))")

# Execute CREATE TABLE statements
curl -X POST "http://localhost:8083/v1/sessions/$SESSION/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "CREATE TABLE ..."}'

# Execute INSERT INTO
curl -X POST "http://localhost:8083/v1/sessions/$SESSION/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "INSERT INTO sink_table SELECT ... FROM source_table"}'
```

### Method 3: Using SQL Client

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e http://localhost:8083
```

Then paste your SQL statements.

## Verifying Results

### Check if topic exists

```bash
podman exec kafka kafka-topics --bootstrap-server localhost:9092 --list
```

### Consume messages from result topic

```bash
podman exec kafka kafka-console-consumer \
  --bootstrap-server localhost:9092 \
  --topic query-results \
  --from-beginning
```

### Check message count

```bash
podman exec kafka kafka-run-class kafka.tools.GetOffsetShell \
  --broker-list localhost:9092 \
  --topic query-results
```

## Important Notes

1. **Streaming Mode**: Queries run continuously. They process new messages as they arrive.

2. **Topic Creation**: Kafka topics are created automatically when first message is written.

3. **Group IDs**: Use different `group.id` for source and sink to avoid conflicts.

4. **Schema Matching**: Sink table schema must match SELECT statement output.

5. **JSON Format**: Both source and sink should use compatible JSON formats.

## Troubleshooting

### No messages in sink topic

- Check if source topic has messages
- Verify INSERT INTO query is running (check Flink jobs)
- Check for errors in Flink logs

### Schema mismatch

- Ensure sink table columns match SELECT output
- Check data types are compatible

### Connection issues

- Verify `bootstrap.servers` is correct
- Check Kafka is accessible from Flink
- Ensure topics exist or can be auto-created

## Files

- `flink-query-to-kafka-simple.sql` - Simple example
- `flink-kafka-sink-example.sql` - Multiple examples
- `run-query-to-kafka.sh` - Script to run queries

