# Flink 2.x Kafka Connector Bug - ClassCastException

## The Problem

Both Flink 2.x Kafka connector versions (`4.0.0-2.0` and `4.0.1-2.0`) have a **ClassCastException bug**:

```
java.lang.ClassCastException: cannot assign instance of 
org.apache.flink.streaming.connectors.kafka.table.DynamicKafkaDeserializationSchema 
to field org.apache.flink.connector.kafka.source.KafkaSource.deserializationSchema 
of type org.apache.flink.connector.kafka.source.reader.deserializer.KafkaRecordDeserializationSchema
```

## Root Cause

The Flink 2.x connectors contain **both** old and new API code:
- Old API: `org.apache.flink.streaming.connectors.kafka.table.DynamicKafkaDeserializationSchema`
- New API: `org.apache.flink.connector.kafka.source.reader.deserializer.KafkaRecordDeserializationSchema`

The connector incorrectly tries to use the old API with the new `KafkaSource` class, causing the ClassCastException.

## Solutions

### Solution 1: Use Flink 1.18.x (RECOMMENDED - Most Stable)

Flink 1.18.x has mature, stable connectors without this bug:

```bash
# Stop current Flink cluster
podman stop flink-jobmanager flink-taskmanager-* sql-gateway

# Start with Flink 1.18.1
podman run -d \
  --name flink-jobmanager \
  --network flink-network \
  -p 8081:8081 \
  flink:1.18.1-scala_2.12 \
  jobmanager

# Start SQL Gateway with Flink 1.18.1
JM_IP=$(podman inspect flink-jobmanager | python3 -c "import sys, json; print(json.load(sys.stdin)[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:1.18.1-scala_2.12 \
  bash -c "cat > /opt/flink/conf/config.yaml <<EOF
rest:
  address: $JM_IP
  port: 8081
jobmanager:
  rpc:
    address: flink-jobmanager
    port: 6123
EOF
bin/sql-gateway.sh start-foreground -Dsql-gateway.endpoint.rest.address=0.0.0.0 -Dsql-gateway.endpoint.rest.port=8083"

# Install Flink 1.18 connector
curl -L -o /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar

podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar sql-gateway:/opt/flink/lib/
podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar flink-jobmanager:/opt/flink/lib/

podman restart sql-gateway
podman restart flink-jobmanager
```

### Solution 2: Use Flink 2.0.x

Flink 2.0.x might have better connector support:

```bash
# Similar to Solution 1, but use flink:2.0.1 instead of 1.18.1
# And use connector 4.0.0-2.0 (which you already have)
```

### Solution 3: Build Connector from Source

Build the connector from Flink 2.1.1 source code:

```bash
git clone https://github.com/apache/flink.git
cd flink
git checkout release-2.1
cd flink-connectors/flink-sql-connector-kafka
mvn clean package -DskipTests

# Copy the built JAR
podman cp target/flink-sql-connector-kafka-*.jar sql-gateway:/opt/flink/lib/
podman cp target/flink-sql-connector-kafka-*.jar flink-jobmanager:/opt/flink/lib/
```

### Solution 4: Wait for Fix

Monitor for newer connector versions that fix this bug:
- Check: https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/
- Look for versions > 4.0.1-2.0

## Recommended Approach

**Use Flink 1.18.1** - it's the most stable option with proven Kafka connector support. Flink 2.x is very new and the ecosystem (connectors) hasn't fully caught up yet.

## Quick Migration Script

```bash
#!/bin/bash
# Migrate from Flink 2.1.1 to 1.18.1 for stable Kafka support

echo "=== Migrating to Flink 1.18.1 ==="
echo ""
echo "This will:"
echo "  1. Stop current Flink 2.1.1 cluster"
echo "  2. Start Flink 1.18.1 cluster"
echo "  3. Install stable Kafka connector"
echo ""
read -p "Continue? [y/N] " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    exit 1
fi

# Stop current cluster
podman stop flink-jobmanager sql-gateway 2>/dev/null
podman stop flink-taskmanager-* 2>/dev/null

# Remove old containers
podman rm flink-jobmanager sql-gateway 2>/dev/null
podman rm flink-taskmanager-* 2>/dev/null

# Start Flink 1.18.1 Job Manager
echo "Starting Flink 1.18.1 Job Manager..."
podman run -d \
  --name flink-jobmanager \
  --network flink-network \
  -p 8081:8081 \
  flink:1.18.1-scala_2.12 \
  jobmanager

sleep 10

# Get Job Manager IP
JM_IP=$(podman inspect flink-jobmanager | python3 -c "import sys, json; print(json.load(sys.stdin)[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

# Start SQL Gateway
echo "Starting SQL Gateway..."
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:1.18.1-scala_2.12 \
  bash -c "cat > /opt/flink/conf/config.yaml <<EOF
rest:
  address: $JM_IP
  port: 8081
jobmanager:
  rpc:
    address: flink-jobmanager
    port: 6123
EOF
bin/sql-gateway.sh start-foreground -Dsql-gateway.endpoint.rest.address=0.0.0.0 -Dsql-gateway.endpoint.rest.port=8083"

sleep 10

# Install Kafka connector
echo "Installing Kafka connector..."
curl -L -o /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar

podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar sql-gateway:/opt/flink/lib/
podman cp /tmp/flink-sql-connector-kafka-3.0.2-1.18.jar flink-jobmanager:/opt/flink/lib/

# Install Kafka clients
curl -L -o /tmp/kafka-clients-3.7.1.jar \
  https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/3.7.1/kafka-clients-3.7.1.jar

podman cp /tmp/kafka-clients-3.7.1.jar sql-gateway:/opt/flink/lib/
podman cp /tmp/kafka-clients-3.7.1.jar flink-jobmanager:/opt/flink/lib/

# Restart
podman restart sql-gateway
podman restart flink-jobmanager
sleep 10

echo ""
echo "=== Migration Complete ==="
echo ""
echo "Flink 1.18.1 is now running with stable Kafka connector support."
echo "Try your queries - they should work without ClassCastException!"
```

## Summary

- **Problem**: Flink 2.x connectors have ClassCastException bug
- **Root Cause**: Connectors mix old and new API code
- **Best Solution**: Use Flink 1.18.1 (most stable)
- **Alternative**: Build connector from source or wait for fix

**Recommendation**: Migrate to Flink 1.18.1 for production use. Flink 2.x is too new and the connector ecosystem hasn't fully stabilized yet.

