# Fix: ClassNotFoundException for KafkaSource (Final Solution)

## The Error

```
java.lang.ClassNotFoundException: org.apache.flink.connector.kafka.source.KafkaSource
```

Even though all JARs are installed correctly.

## Root Cause

The `KafkaSource` class **exists** in `flink-connector-kafka-4.0.1-2.0.jar` (verified). The issue might be:

1. **SQL Gateway classpath**: The JAR might not be in the classpath when SQL Gateway starts
2. **JAR loading order**: Flink might need the connector loaded in a specific order
3. **Classloader issues**: SQL Gateway might have a different classloader context

## Solution: Ensure Proper Classpath

### Step 1: Verify JARs Are Present

```bash
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka

# Should see:
# flink-connector-kafka-4.0.1-2.0.jar (365KB)
# flink-sql-connector-kafka-4.0.1-2.0.jar (9.4MB)
# kafka-clients-3.7.1.jar (7.8MB)
```

### Step 2: Verify KafkaSource Exists

```bash
podman exec sql-gateway bash -c 'cd /opt/flink/lib && unzip -l flink-connector-kafka-4.0.1-2.0.jar | grep KafkaSource'

# Should see:
# org/apache/flink/connector/kafka/source/KafkaSource.class
```

### Step 3: Restart SQL Gateway Properly

```bash
# Stop and remove SQL Gateway
podman stop sql-gateway
podman rm sql-gateway

# Recreate with all connectors
./start-sql-gateway-reliable.sh

# OR manually start with correct config
JM_IP=$(podman inspect flink-jobmanager | python3 -c "import sys, json; print(json.load(sys.stdin)[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:latest \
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

# Wait for startup
sleep 10

# Install all Kafka dependencies
./install-kafka-clients.sh
./install-kafka-connector-complete.sh

# Restart again to load everything
podman restart sql-gateway
sleep 10
```

## Alternative: Check If SQL Connector Includes Base Classes

Sometimes the SQL connector includes all dependencies. Let's check:

```bash
podman exec sql-gateway bash -c 'cd /opt/flink/lib && unzip -l flink-sql-connector-kafka-4.0.1-2.0.jar | grep KafkaSource'
```

If the SQL connector **includes** `KafkaSource`, you might not need the base connector in the classpath.

## Troubleshooting: Check Class Loading

### Check Flink Logs

```bash
# Check for class loading errors
podman logs sql-gateway --tail 100 | grep -i "classnotfound\|classpath\|kafka"
```

### Verify Job Manager Can Load Classes

The SQL Gateway submits jobs to the Job Manager, which also needs the classes:

```bash
# Check Job Manager JARs
podman exec flink-jobmanager ls -lh /opt/flink/lib/ | grep -i kafka

# If missing, copy from SQL Gateway
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka | while read line; do
    JAR=$(echo "$line" | awk '{print $NF}')
    podman cp "sql-gateway:/opt/flink/lib/$JAR" "/tmp/$JAR"
    podman cp "/tmp/$JAR" "flink-jobmanager:/opt/flink/lib/"
done

# Restart Job Manager
podman restart flink-jobmanager
sleep 10
```

## Important: Job Manager Also Needs JARs

The SQL Gateway submits jobs to the **Job Manager**, which executes them. The Job Manager also needs all the Kafka connector JARs in its classpath!

```bash
# Copy all Kafka JARs to Job Manager
podman exec sql-gateway ls /opt/flink/lib/*kafka* | while read jar; do
    JAR_NAME=$(basename "$jar")
    podman cp "$jar" "flink-jobmanager:/opt/flink/lib/$JAR_NAME"
done

# Also copy kafka-clients
podman exec sql-gateway ls /opt/flink/lib/kafka-clients* | while read jar; do
    JAR_NAME=$(basename "$jar")
    podman cp "$jar" "flink-jobmanager:/opt/flink/lib/$JAR_NAME"
done

# Restart both
podman restart flink-jobmanager
podman restart sql-gateway
sleep 15
```

## Complete Installation Script

```bash
#!/bin/bash
# Complete Kafka connector installation for SQL Gateway AND Job Manager

echo "=== Installing Kafka Connectors ==="

# 1. Install to SQL Gateway
./install-kafka-clients.sh
./install-kafka-connector-complete.sh

# 2. Copy to Job Manager
echo ""
echo "=== Installing to Job Manager ==="
podman exec sql-gateway ls /opt/flink/lib/*kafka* /opt/flink/lib/kafka-clients* 2>/dev/null | while read jar; do
    JAR_NAME=$(basename "$jar")
    echo "Copying $JAR_NAME to Job Manager..."
    podman cp "$jar" "flink-jobmanager:/opt/flink/lib/$JAR_NAME" 2>/dev/null || true
done

# 3. Restart both
echo ""
echo "=== Restarting Flink Components ==="
podman restart flink-jobmanager
sleep 10
podman restart sql-gateway
sleep 10

echo ""
echo "=== Verification ==="
echo "SQL Gateway JARs:"
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka
echo ""
echo "Job Manager JARs:"
podman exec flink-jobmanager ls -lh /opt/flink/lib/ | grep -i kafka
```

## Summary

- **Error**: `ClassNotFoundException: KafkaSource`
- **Cause**: JAR might not be in Job Manager's classpath (jobs execute there!)
- **Solution**: Install Kafka connectors to **both** SQL Gateway AND Job Manager
- **Key Point**: Jobs execute on Job Manager/Task Managers, so they need the JARs too!

**Most likely issue**: The Job Manager doesn't have the Kafka connector JARs!

