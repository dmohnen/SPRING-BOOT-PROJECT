# Fix: ClassCastException - Final Solution

## The Error

```
java.lang.ClassCastException: cannot assign instance of 
org.apache.flink.streaming.connectors.kafka.table.DynamicKafkaDeserializationSchema 
to field org.apache.flink.connector.kafka.source.KafkaSource.deserializationSchema 
of type org.apache.flink.connector.kafka.source.reader.deserializer.KafkaRecordDeserializationSchema
```

## Root Cause

The SQL connector `flink-sql-connector-kafka-4.0.1-2.0.jar` contains **both** old and new API code:
- Old API: `org.apache.flink.streaming.connectors.kafka.table.DynamicKafkaDeserializationSchema`
- New API: `org.apache.flink.connector.kafka.source.reader.deserializer.KafkaRecordDeserializationSchema`

The connector is trying to use the old API, but `KafkaSource` expects the new API. This is a **bug in the connector version 4.0.1-2.0**.

## Solutions

### Solution 1: Use Flink 1.18 Connector (Most Stable)

Flink 1.18 connectors are more mature and stable:

```bash
# Remove current connector
podman exec sql-gateway rm /opt/flink/lib/flink-sql-connector-kafka-4.0.1-2.0.jar
podman exec flink-jobmanager rm /opt/flink/lib/flink-sql-connector-kafka-4.0.1-2.0.jar

# Download Flink 1.18 connector (compatible with Flink 2.x)
curl -L -o /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar

# Install
podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar sql-gateway:/opt/flink/lib/
podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar flink-jobmanager:/opt/flink/lib/

# Restart
podman restart sql-gateway
podman restart flink-jobmanager
sleep 10
```

### Solution 2: Try Version 4.0.0-2.0

Version 4.0.0 might not have this issue:

```bash
# Remove current
podman exec sql-gateway rm /opt/flink/lib/flink-sql-connector-kafka-4.0.1-2.0.jar
podman exec flink-jobmanager rm /opt/flink/lib/flink-sql-connector-kafka-4.0.1-2.0.jar

# Download 4.0.0
curl -L -o /tmp/flink-sql-connector-kafka-4.0.0-2.0.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/4.0.0-2.0/flink-sql-connector-kafka-4.0.0-2.0.jar

# Install
podman cp /tmp/flink-sql-connector-kafka-4.0.0-2.0.jar sql-gateway:/opt/flink/lib/
podman cp /tmp/flink-sql-connector-kafka-4.0.0-2.0.jar flink-jobmanager:/opt/flink/lib/

# Restart
podman restart sql-gateway
podman restart flink-jobmanager
sleep 10
```

### Solution 3: Use DataStream API Instead of SQL

If SQL connector has issues, use DataStream API directly (more complex but more control):

```java
// Use KafkaSource directly with DataStream API
KafkaSource<String> source = KafkaSource.<String>builder()
    .setBootstrapServers("kafka:9092")
    .setTopics("user-actions")
    .setDeserializer(new SimpleStringSchema())
    .build();

DataStream<String> stream = env.fromSource(source, ...);
```

### Solution 4: Wait for Fix or Use Different Flink Version

This appears to be a bug in connector version 4.0.1-2.0. Options:
- Wait for a fix in a newer connector version
- Use Flink 1.18.x which has stable connectors
- Use Flink 2.0.x if connector 4.0.0-2.0 works

## Recommended: Try Flink 1.18 Connector

The Flink 1.18 connector (3.0.2-1.18) is more mature and should work with Flink 2.1.1:

```bash
#!/bin/bash
# Install Flink 1.18 Kafka connector (more stable)

echo "=== Installing Flink 1.18 Kafka Connector ==="

# Remove current
podman exec sql-gateway rm -f /opt/flink/lib/flink-sql-connector-kafka-*.jar
podman exec flink-jobmanager rm -f /opt/flink/lib/flink-sql-connector-kafka-*.jar

# Download
curl -L -o /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar

# Install
podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar sql-gateway:/opt/flink/lib/
podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar flink-jobmanager:/opt/flink/lib/

# Restart
podman restart sql-gateway
podman restart flink-jobmanager
sleep 10

echo "✓ Installed Flink 1.18 connector"
echo "Try your query again!"
```

## Summary

- **Error**: ClassCastException - API version mismatch in connector
- **Cause**: Connector 4.0.1-2.0 has bug mixing old and new APIs
- **Solution 1**: Use Flink 1.18 connector (3.0.2-1.18) - **Recommended**
- **Solution 2**: Try connector 4.0.0-2.0
- **Solution 3**: Use DataStream API instead
- **Solution 4**: Wait for fix or downgrade Flink

**Try Solution 1 first** - the Flink 1.18 connector is more stable and should work with Flink 2.1.1!

