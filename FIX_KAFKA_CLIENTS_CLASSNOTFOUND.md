# Fix: ClassNotFoundException for Kafka Clients

## The Error

```
java.lang.ClassNotFoundException: org.apache.kafka.clients.consumer.OffsetResetStrategy
```

## Root Cause

The Kafka client libraries (`kafka-clients`) are missing from Flink's classpath. While the Flink Kafka connectors include the connectors themselves, they may not include all the underlying Kafka client dependencies.

The `OffsetResetStrategy` class is part of the `kafka-clients` library, which is required for Kafka consumer operations.

## Solution

Install the Kafka clients library:

### Quick Fix: Use the Install Script

```bash
./install-kafka-clients.sh
```

This script:
1. Downloads `kafka-clients-3.7.1.jar`
2. Installs it to `/opt/flink/lib/` in the SQL Gateway container
3. Restarts the SQL Gateway

### Manual Installation

```bash
# Download Kafka clients
curl -L -o /tmp/kafka-clients-3.7.1.jar \
  https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/3.7.1/kafka-clients-3.7.1.jar

# Copy to container
podman cp /tmp/kafka-clients-3.7.1.jar sql-gateway:/opt/flink/lib/

# Restart SQL Gateway
podman restart sql-gateway
sleep 10
```

## Verify Installation

```bash
# Check Kafka clients is installed
podman exec sql-gateway ls -lh /opt/flink/lib/kafka-clients-*.jar

# Should see:
# kafka-clients-3.7.1.jar (~3.5MB)
```

## Complete Kafka Setup

For full Kafka support in Flink, you need **three** components:

1. **Kafka Clients** (`kafka-clients-*.jar`) - Kafka client library
2. **Base Connector** (`flink-connector-kafka-*.jar`) - Flink Kafka connector base
3. **SQL Connector** (`flink-sql-connector-kafka-*.jar`) - SQL/Table API support

Install all three:

```bash
# 1. Install Kafka clients
./install-kafka-clients.sh

# 2. Install connectors (if not already installed)
./install-kafka-connector-complete.sh
```

Or install everything at once:

```bash
# Install Kafka clients
./install-kafka-clients.sh

# Verify all Kafka JARs are present
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka

# Should see:
# kafka-clients-3.7.1.jar
# flink-connector-kafka-4.0.1-2.0.jar
# flink-sql-connector-kafka-4.0.1-2.0.jar
```

## Version Compatibility

- **Kafka Clients**: 3.7.1 (compatible with Kafka 3.x)
- **Flink Connector**: 4.0.1-2.0 (for Flink 2.0/2.1)

The Kafka clients version should be compatible with your Kafka broker version. Check your Kafka version:

```bash
podman exec kafka kafka-broker-api-versions --version 2>/dev/null || echo "Check Kafka container logs"
```

## Troubleshooting

### Still Getting ClassNotFoundException?

1. **Verify all JARs are installed:**
   ```bash
   podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka
   ```

2. **Check SQL Gateway logs:**
   ```bash
   podman logs sql-gateway --tail 50 | grep -i "classnotfound\|kafka"
   ```

3. **Restart SQL Gateway:**
   ```bash
   podman restart sql-gateway
   sleep 10
   ```

4. **Verify version compatibility:**
   - Kafka clients should match or be compatible with your Kafka broker
   - Flink connector version should match your Flink version

### Different Kafka Version?

If you're using a different Kafka version, adjust the Kafka clients version:

```bash
# For Kafka 2.x
curl -L -o /tmp/kafka-clients-2.8.2.jar \
  https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/2.8.2/kafka-clients-2.8.2.jar

# For Kafka 3.0.x
curl -L -o /tmp/kafka-clients-3.0.2.jar \
  https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/3.0.2/kafka-clients-3.0.2.jar

podman cp /tmp/kafka-clients-*.jar sql-gateway:/opt/flink/lib/
podman restart sql-gateway
```

## Summary

- **Error**: `ClassNotFoundException: OffsetResetStrategy`
- **Cause**: Missing `kafka-clients` library
- **Solution**: Install `kafka-clients-3.7.1.jar`
- **Script**: `./install-kafka-clients.sh` automates this
- **Requirement**: Need Kafka clients + base connector + SQL connector

Once installed, your Kafka queries should work!

