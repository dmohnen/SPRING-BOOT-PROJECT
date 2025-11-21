# Fix: ClassCastException - DynamicKafkaDeserializationSchema

## The Error

```
java.lang.ClassCastException: cannot assign instance of 
org.apache.flink.streaming.connectors.kafka.table.DynamicKafkaDeserializationSchema 
to field org.apache.flink.connector.kafka.source.KafkaSource.deserializationSchema 
of type org.apache.flink.connector.kafka.source.reader.deserializer.KafkaRecordDeserializationSchema
```

## Root Cause

This is a **version incompatibility** issue. The SQL connector (`flink-sql-connector-kafka`) is using the **old API** (`org.apache.flink.streaming.connectors.kafka.table.DynamicKafkaDeserializationSchema`) while the base connector (`flink-connector-kafka`) expects the **new API** (`KafkaRecordDeserializationSchema`).

This happens when:
1. The SQL connector version doesn't match the base connector version
2. The SQL connector includes old code that's incompatible with the new base connector
3. There's a mismatch in Flink versions

## Solution: Use Compatible Versions

The issue is that `4.0.1-2.0` versions may have this incompatibility. We need to ensure both connectors are from compatible releases.

### Option 1: Try Different Connector Version

For Flink 2.1.1, try using a connector version that's specifically built for it, or use a universal connector:

```bash
# Remove current connectors
podman exec sql-gateway rm /opt/flink/lib/flink-connector-kafka-4.0.1-2.0.jar
podman exec sql-gateway rm /opt/flink/lib/flink-sql-connector-kafka-4.0.1-2.0.jar

# Try using the SQL connector that includes everything (fat JAR)
# The SQL connector should include all dependencies
```

### Option 2: Use Only SQL Connector (Recommended)

The SQL connector should be self-contained. Try using **only** the SQL connector and remove the base connector:

```bash
# Remove base connector (SQL connector should include it)
podman exec sql-gateway rm /opt/flink/lib/flink-connector-kafka-4.0.1-2.0.jar

# Keep only SQL connector
podman exec sql-gateway ls -lh /opt/flink/lib/flink-sql-connector-kafka-*.jar

# Restart
podman restart sql-gateway
podman restart flink-jobmanager
sleep 10
```

### Option 3: Check SQL Connector Contents

The SQL connector JAR should include all necessary classes. Let's verify:

```bash
# Check if SQL connector has the new API classes
podman exec sql-gateway bash -c 'cd /opt/flink/lib && unzip -l flink-sql-connector-kafka-4.0.1-2.0.jar | grep "KafkaRecordDeserializationSchema"'

# Check if it has the old API classes
podman exec sql-gateway bash -c 'cd /opt/flink/lib && unzip -l flink-sql-connector-kafka-4.0.1-2.0.jar | grep "DynamicKafkaDeserializationSchema"'
```

If the SQL connector has both, there's a conflict. If it only has the old API, that's the problem.

## Quick Fix: Remove Base Connector

The SQL connector should be self-contained. Try removing the base connector:

```bash
#!/bin/bash
# Fix ClassCastException by removing conflicting base connector

echo "=== Fixing ClassCastException ==="
echo ""

echo "1. Removing base connector (SQL connector should be self-contained)..."
podman exec sql-gateway rm -f /opt/flink/lib/flink-connector-kafka-4.0.1-2.0.jar
podman exec flink-jobmanager rm -f /opt/flink/lib/flink-connector-kafka-4.0.1-2.0.jar

echo "2. Verifying SQL connector is present..."
podman exec sql-gateway ls -lh /opt/flink/lib/flink-sql-connector-kafka-*.jar
podman exec flink-jobmanager ls -lh /opt/flink/lib/flink-sql-connector-kafka-*.jar

echo ""
echo "3. Restarting components..."
podman restart sql-gateway
podman restart flink-jobmanager
sleep 10

echo ""
echo "✓ Done. The SQL connector should include all necessary classes."
echo "Try your query again."
```

## Why This Happens

The Flink Kafka connector architecture changed:
- **Old API**: `org.apache.flink.streaming.connectors.kafka.*` (Flink 1.x style)
- **New API**: `org.apache.flink.connector.kafka.*` (Flink 2.x style)

The SQL connector for Flink 2.x should use the new API, but if it's trying to use the old API while the base connector uses the new API, you get this ClassCastException.

## Summary

- **Error**: ClassCastException - API version mismatch
- **Cause**: SQL connector using old API, base connector using new API
- **Solution 1**: Remove base connector (SQL connector should be self-contained)
- **Solution 2**: Use compatible connector versions
- **Key Point**: The SQL connector JAR should include everything needed

Try removing the base connector first - the SQL connector should work standalone!

