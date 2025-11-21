# Install Kafka Connector for Flink 2.1.1

## Quick Install

```bash
./install-kafka-connector-fixed.sh
```

## What It Does

1. Downloads `flink-sql-connector-kafka-4.0.1-2.0.jar` (compatible with Flink 2.1.1)
2. Installs it to `/opt/flink/lib/` in the SQL Gateway container
3. Restarts the SQL Gateway

## Verify Installation

```bash
# Check connector is installed
podman exec sql-gateway ls -lh /opt/flink/lib/flink-sql-connector-kafka-*.jar

# Test SQL Gateway
curl http://localhost:8083/info
```

## Use It

Once installed, you can create Kafka tables:

```sql
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json'
);
```

## Done!

The Kafka connector is now installed and ready to use.

