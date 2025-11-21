# Fix: ClassNotFoundException for KafkaSource

## The Error

```
java.lang.ClassNotFoundException: org.apache.flink.connector.kafka.source.KafkaSource
```

## Root Cause

The `KafkaSource` class is in the **base Kafka connector** (`flink-connector-kafka`), not the SQL connector. You need both:

1. `flink-connector-kafka-4.0.1-2.0.jar` - Base connector with `KafkaSource`
2. `flink-sql-connector-kafka-4.0.1-2.0.jar` - SQL connector for table API

The SQL connector depends on the base connector for the actual implementation.

## Solution

Install **both** connectors:

### Quick Fix: Use the Complete Install Script

```bash
./install-kafka-connector-complete.sh
```

This installs both the base connector and SQL connector.

### Manual Installation

```bash
# 1. Download base connector
curl -L -o /tmp/flink-connector-kafka-4.0.1-2.0.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-connector-kafka/4.0.1-2.0/flink-connector-kafka-4.0.1-2.0.jar

# 2. Download SQL connector
curl -L -o /tmp/flink-sql-connector-kafka-4.0.1-2.0.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/4.0.1-2.0/flink-sql-connector-kafka-4.0.1-2.0.jar

# 3. Install both to container
podman cp /tmp/flink-connector-kafka-4.0.1-2.0.jar sql-gateway:/opt/flink/lib/
podman cp /tmp/flink-sql-connector-kafka-4.0.1-2.0.jar sql-gateway:/opt/flink/lib/

# 4. Restart SQL Gateway
podman restart sql-gateway
sleep 10
```

## Verify Installation

```bash
# Check both connectors are installed
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka

# Should see:
# flink-connector-kafka-4.0.1-2.0.jar
# flink-sql-connector-kafka-4.0.1-2.0.jar
```

## Understanding the Two Connectors

1. **Base Connector** (`flink-connector-kafka`):
   - Contains `KafkaSource` and `KafkaSink` classes
   - Required for DataStream API
   - Also required as a dependency for SQL connector

2. **SQL Connector** (`flink-sql-connector-kafka`):
   - Adds SQL/Table API support
   - Depends on base connector
   - Provides `'connector' = 'kafka'` for CREATE TABLE statements

## Test It

After installing both, test with a CREATE TABLE:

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

If you still get `ClassNotFoundException`, restart the SQL Gateway:

```bash
podman restart sql-gateway
sleep 10
```

## Summary

- **Error**: `ClassNotFoundException: KafkaSource`
- **Cause**: Missing base connector (`flink-connector-kafka`)
- **Solution**: Install both base connector AND SQL connector
- **Script**: `./install-kafka-connector-complete.sh` installs both

Both connectors are needed for Kafka support in Flink SQL!

