# Complete Kafka Connector Installation for Flink 2.1.1

## Required Connectors

For Flink 2.1.1, you need **both** Kafka connectors:

1. **Base Connector** (`flink-connector-kafka-4.0.1-2.0.jar` ~365KB)
   - Contains `KafkaSource` and `KafkaSink` classes
   - Required for the actual Kafka connection implementation

2. **SQL Connector** (`flink-sql-connector-kafka-4.0.1-2.0.jar` ~9.4MB)
   - Adds SQL/Table API support
   - Depends on base connector
   - Provides `'connector' = 'kafka'` syntax

## Quick Install

```bash
./install-kafka-connector-complete.sh
```

This installs both connectors automatically.

## Manual Install

```bash
# 1. Download base connector (contains KafkaSource)
curl -L -o /tmp/flink-connector-kafka-4.0.1-2.0.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-connector-kafka/4.0.1-2.0/flink-connector-kafka-4.0.1-2.0.jar

# 2. Download SQL connector
curl -L -o /tmp/flink-sql-connector-kafka-4.0.1-2.0.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/4.0.1-2.0/flink-sql-connector-kafka-4.0.1-2.0.jar

# 3. Install both to SQL Gateway
podman cp /tmp/flink-connector-kafka-4.0.1-2.0.jar sql-gateway:/opt/flink/lib/
podman cp /tmp/flink-sql-connector-kafka-4.0.1-2.0.jar sql-gateway:/opt/flink/lib/

# 4. Restart SQL Gateway
podman restart sql-gateway
sleep 10
```

## Verify Installation

```bash
# Check both are installed
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka

# Should see:
# flink-connector-kafka-4.0.1-2.0.jar (~365KB)
# flink-sql-connector-kafka-4.0.1-2.0.jar (~9.4MB)
```

## Common Errors and Solutions

### Error: `ClassNotFoundException: KafkaSource`

**Cause**: Missing base connector (`flink-connector-kafka`)

**Solution**: Install the base connector:
```bash
podman cp /tmp/flink-connector-kafka-4.0.1-2.0.jar sql-gateway:/opt/flink/lib/
podman restart sql-gateway
```

### Error: `ValidationException: Could not find any factory for identifier 'kafka'`

**Cause**: Missing SQL connector (`flink-sql-connector-kafka`)

**Solution**: Install the SQL connector:
```bash
podman cp /tmp/flink-sql-connector-kafka-4.0.1-2.0.jar sql-gateway:/opt/flink/lib/
podman restart sql-gateway
```

## Test It

After installing both connectors:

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

## File Sizes

- Base connector: ~365KB (normal size - it's a thin JAR)
- SQL connector: ~9.4MB (includes dependencies)

Both sizes are correct!

## Summary

- ✅ **Both connectors required** for full Kafka support
- ✅ **Base connector** provides `KafkaSource` class
- ✅ **SQL connector** provides SQL/Table API syntax
- ✅ **Version format**: `4.0.1-2.0` (connector version 4.0.1 for Flink 2.0/2.1)

Install both and you're good to go!

