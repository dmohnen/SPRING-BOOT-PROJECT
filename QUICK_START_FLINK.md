# Quick Start: Query Kafka with Flink SQL Gateway

## Step 1: Install Kafka Connector (if needed)

The Kafka connector may not be included by default. Install it:

```bash
# Download Kafka connector for Flink 1.17.2
cd /tmp
wget https://repo.maven.apache.org/maven2/org/apache/flink/flink-sql-connector-kafka/1.17.2/flink-sql-connector-kafka-1.17.2.jar


podman cp flink-sql-connector-kafka-1.17.2.jar sql-gateway:/opt/flink/lib/
podman cp flink-sql-connector-kafka-1.17.2.jar flink-jobmanager:/opt/flink/lib/
podman cp flink-sql-connector-kafka-1.17.2.jar flink-taskmanager-1:/opt/flink/lib/
podman cp flink-sql-connector-kafka-1.17.2.jar flink-taskmanager-2:/opt/flink/lib/
podman cp flink-sql-connector-kafka-1.17.2.jar flink-taskmanager-3:/opt/flink/lib/

# Restart containers to load the connector
podman restart sql-gateway flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3
```

## Step 2: Connect to SQL Client

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh embedded
```

## Step 3: Create Table and Query

Once in the SQL client, run:

```sql
-- Create table
-- Note: 'user' is a reserved keyword in Flink SQL, so it must be quoted with backticks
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

-- Query data
SELECT * FROM user_actions LIMIT 10;

-- Count per user
SELECT `user`, COUNT(*) as count FROM user_actions GROUP BY `user`;
```

## Alternative: Use the Helper Script

```bash
./flink-query-kafka.sh
```

## Alternative: Use SQL File

```bash
podman exec -i sql-gateway /opt/flink/bin/sql-client.sh embedded < flink-kafka-queries.sql
```

## Troubleshooting

### "Table not found" or connector errors

1. Verify Kafka connector is installed (see Step 1)
2. Check Flink can reach Kafka:
   ```bash
   podman exec -it sql-gateway ping -c 2 kafka
   ```
3. If ping fails, use `host.docker.internal:9092` or the actual Kafka IP

### Connection issues

If `kafka:9092` doesn't work, try:
- `host.docker.internal:9092` (if on Mac/Windows)
- The actual IP address of the Kafka container
- Check network: `podman network inspect <network-name>`

### See full guide

See `FLINK_SQL_GATEWAY.md` for detailed examples and REST API usage.

