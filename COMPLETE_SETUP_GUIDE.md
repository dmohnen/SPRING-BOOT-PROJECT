# Complete Setup Guide: Kafka + Flink + Spring Boot

This guide will help you set up a complete streaming pipeline with:
- **Kafka**: Message broker
- **Flink**: Stream processing
- **Spring Boot**: Message producer

## Prerequisites

- Podman (or Docker) installed
- Java 17+ installed
- Maven installed
- Python 3 (for helper scripts)

## Step 1: Start Zookeeper

Zookeeper is required for Kafka:

```bash
podman run -d \
  --name zookeeper \
  --network kafka_default \
  -p 2181:2181 \
  -e ZOOKEEPER_CLIENT_PORT=2181 \
  -e ZOOKEEPER_TICK_TIME=2000 \
  confluentinc/cp-zookeeper:7.5.0
```

Wait 10 seconds for Zookeeper to start.

## Step 2: Start Kafka

Start Kafka with proper configuration:

```bash
podman run -d \
  --name kafka \
  --network kafka_default \
  -p 9092:9092 \
  -e KAFKA_BROKER_ID=1 \
  -e KAFKA_LISTENERS=PLAINTEXT://0.0.0.0:9092 \
  -e KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://kafka:9092 \
  -e KAFKA_LISTENER_SECURITY_PROTOCOL_MAP=PLAINTEXT:PLAINTEXT \
  -e KAFKA_INTER_BROKER_LISTENER_NAME=PLAINTEXT \
  -e KAFKA_ZOOKEEPER_CONNECT=zookeeper:2181 \
  -e KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR=1 \
  confluentinc/cp-kafka:7.5.0
```

**Important**: The `-p 9092:9092` port mapping allows the Spring Boot app (running on host) to connect to Kafka.

Wait 30 seconds for Kafka to start.

### Verify Kafka

```bash
# Check Kafka is running
podman ps | grep kafka

# Test Kafka
podman exec kafka kafka-topics --bootstrap-server localhost:9092 --list
```

## Step 3: Create Kafka Topic

```bash
podman exec kafka kafka-topics \
  --bootstrap-server localhost:9092 \
  --create \
  --topic user-actions \
  --partitions 1 \
  --replication-factor 1
```

### Verify Topic

```bash
podman exec kafka kafka-topics \
  --bootstrap-server localhost:9092 \
  --describe \
  --topic user-actions
```

You should see the topic with a leader (not "none").

## Step 4: Start Flink Job Manager

```bash
# Create Flink network
podman network create flink-network 2>/dev/null || true

# Start Job Manager
podman run -d \
  --name flink-jobmanager \
  --hostname flink-jobmanager \
  --network flink-network \
  --network kafka_default \
  -p 8081:8081 \
  -e JOB_MANAGER_RPC_ADDRESS=flink-jobmanager \
  flink:1.18.1-scala_2.12 \
  jobmanager
```

Wait 20 seconds for Job Manager to start.

### Verify Job Manager

```bash
# Check it's running
podman ps | grep flink-jobmanager

# Check web UI
curl http://localhost:8081/overview
```

## Step 5: Install Kafka Connector in Job Manager

Flink needs the Kafka connector JARs:

```bash
# Download Kafka connector
podman exec flink-jobmanager bash -c "
  cd /opt/flink/lib && \
  wget -q https://repo1.maven.org/maven2/org/apache/flink/flink-connector-kafka/3.0.2-1.18/flink-connector-kafka-3.0.2-1.18.jar && \
  wget -q https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar && \
  wget -q https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/3.7.1/kafka-clients-3.7.1.jar
"

# Restart Job Manager
podman restart flink-jobmanager
sleep 15
```

## Step 6: Start Flink Task Managers

Start at least one Task Manager:

```bash
podman run -d \
  --name flink-taskmanager-1 \
  --network flink-network \
  --network kafka_default \
  -e JOB_MANAGER_RPC_ADDRESS=flink-jobmanager \
  flink:1.18.1-scala_2.12 \
  taskmanager
```

Wait 15 seconds for Task Manager to register.

### Install Kafka Connector in Task Manager

```bash
podman exec flink-taskmanager-1 bash -c "
  cd /opt/flink/lib && \
  wget -q https://repo1.maven.org/maven2/org/apache/flink/flink-connector-kafka/3.0.2-1.18/flink-connector-kafka-3.0.2-1.18.jar && \
  wget -q https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar && \
  wget -q https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/3.7.1/kafka-clients-3.7.1.jar
"

podman restart flink-taskmanager-1
sleep 15
```

### Verify Task Manager

```bash
# Check registration
curl -s http://localhost:8081/overview | python3 -c \
  "import sys, json; d=json.load(sys.stdin); print(f\"Task Managers: {d.get('taskmanagers', 0)}\"); print(f\"Slots: {d.get('slots-total', 0)}\")"
```

## Step 7: Start Flink SQL Gateway

```bash
# Get Job Manager IP
JM_IP=$(podman inspect flink-jobmanager | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   flink_net=[k for k in nets.keys() if 'flink' in k.lower()]; \
   print(nets[flink_net[0]].get('IPAddress', '') if flink_net and nets[flink_net[0]].get('IPAddress') else '')")

# Start SQL Gateway
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:1.18.1-scala_2.12 \
  bash -c "bin/sql-gateway.sh start-foreground \
    -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
    -Dsql-gateway.endpoint.rest.port=8083 \
    -Djobmanager.rpc.address=flink-jobmanager \
    -Drest.address=$JM_IP \
    -Drest.port=8081"
```

Wait 20 seconds for SQL Gateway to start.

### Install Kafka Connector in SQL Gateway

```bash
podman exec sql-gateway bash -c "
  cd /opt/flink/lib && \
  wget -q https://repo1.maven.org/maven2/org/apache/flink/flink-connector-kafka/3.0.2-1.18/flink-connector-kafka-3.0.2-1.18.jar && \
  wget -q https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar && \
  wget -q https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/3.7.1/kafka-clients-3.7.1.jar
"

podman restart sql-gateway
sleep 20
```

### Fix SQL Gateway Connection

Update SQL Gateway config to connect to Job Manager:

```bash
podman exec sql-gateway bash -c "
  JM_IP=\$(podman inspect flink-jobmanager | python3 -c \
    'import sys, json; d=json.load(sys.stdin)[0]; \
     nets=d.get(\"NetworkSettings\", {}).get(\"Networks\", {}); \
     flink_net=[k for k in nets.keys() if \"flink\" in k.lower()]; \
     print(nets[flink_net[0]].get(\"IPAddress\", \"\") if flink_net and nets[flink_net[0]].get(\"IPAddress\") else \"\")')
  
  sed -i '/^rest\.address:/d' /opt/flink/conf/flink-conf.yaml
  sed -i '/^jobmanager\.rpc\.address:/d' /opt/flink/conf/flink-conf.yaml
  echo \"rest.address: \$JM_IP\" >> /opt/flink/conf/flink-conf.yaml
  echo \"jobmanager.rpc.address: flink-jobmanager\" >> /opt/flink/conf/flink-conf.yaml
"

podman restart sql-gateway
sleep 20
```

### Verify SQL Gateway

```bash
# Check it's running
curl http://localhost:8083/info

# Test session creation
curl -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{}'
```

## Step 8: Configure Spring Boot App

Update `src/main/resources/application.properties`:

```properties
# Kafka Configuration
spring.kafka.bootstrap-servers=localhost:9092

# Kafka Topic Configuration
kafka.topic.name=user-actions

# Kafka Streaming Configuration
kafka.streaming.enabled=true
kafka.streaming.interval.seconds=5
```

**Important**: Use `localhost:9092` because Kafka port is mapped to host.

## Step 9: Start Spring Boot App

```bash
mvn spring-boot:run
```

The app will:
- Connect to Kafka
- Start publishing messages every 5 seconds
- Log "Published message to Kafka" on success

## Step 10: Test the Setup

### Test 1: Verify Kafka Messages

```bash
# Check messages in Kafka
podman exec kafka kafka-console-consumer \
  --bootstrap-server localhost:9092 \
  --topic user-actions \
  --from-beginning \
  --max-messages 5
```

### Test 2: Query with Flink SQL

Create a Flink SQL session and query:

```bash
# Create session
SESSION=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{}' | python3 -c "import sys, json; print(json.load(sys.stdin).get('sessionHandle', ''))")

# Create table
curl -X POST "http://localhost:8083/v1/sessions/$SESSION/statements" \
  -H "Content-Type: application/json" \
  -d '{
    "statement": "SET '\''execution.runtime-mode'\'' = '\''streaming'\''; CREATE TABLE user_actions (`user` STRING, actions ARRAY<STRING>, `timestamp` BIGINT) WITH ('\''connector'\'' = '\''kafka'\'', '\''topic'\'' = '\''user-actions'\'', '\''properties.bootstrap.servers'\'' = '\''kafka:9092'\'', '\''properties.group.id'\'' = '\''test'\'', '\''format'\'' = '\''json'\'', '\''scan.startup.mode'\'' = '\''earliest-offset'\'')"
  }'

# Query
curl -X POST "http://localhost:8083/v1/sessions/$SESSION/statements" \
  -H "Content-Type: application/json" \
  -d '{
    "statement": "SELECT * FROM user_actions"
  }'
```

## Step 11: Verify Everything is Working

### Check All Components

```bash
# Kafka
podman ps | grep kafka
podman exec kafka kafka-topics --bootstrap-server localhost:9092 --list

# Flink Job Manager
curl -s http://localhost:8081/overview | python3 -c \
  "import sys, json; d=json.load(sys.stdin); print(f\"Task Managers: {d.get('taskmanagers', 0)}\")"

# Flink SQL Gateway
curl http://localhost:8083/info

# Spring Boot
ps aux | grep DemoApplication | grep -v grep
```

## Common Issues and Fixes

### Issue 1: Kafka "No route to host"

**Problem**: Spring Boot can't connect to Kafka.

**Fix**: Ensure Kafka port is mapped:
```bash
podman ps | grep kafka  # Should show 0.0.0.0:9092->9092
```

If not mapped, restart Kafka with port mapping (see Step 2).

### Issue 2: Flink "describeTopics timeout"

**Problem**: Flink can't get Kafka metadata.

**Fix**: 
1. Check Kafka has a leader: `podman exec kafka kafka-topics --bootstrap-server localhost:9092 --describe --topic user-actions`
2. If leader is "none", restart Kafka with `KAFKA_BROKER_ID=1`

### Issue 3: SQL Gateway "Connection refused"

**Problem**: SQL Gateway can't connect to Job Manager.

**Fix**: Update SQL Gateway config (see Step 7) or run:
```bash
./fix-sql-gateway-connection-permanent.sh
```

### Issue 4: No messages in Flink query

**Problem**: Query returns no data.

**Fixes**:
1. Check Spring Boot is publishing: Look for "Published message to Kafka" in logs
2. Use `'scan.startup.mode' = 'earliest-offset'` to read existing messages
3. Wait a few seconds for streaming to start

### Issue 5: Task Manager not registering

**Problem**: No Task Managers available.

**Fix**:
1. Check Task Manager is on `flink-network`: `podman inspect flink-taskmanager-1 | grep -A 5 Networks`
2. Check `JOB_MANAGER_RPC_ADDRESS=flink-jobmanager` is set
3. Verify Job Manager hostname is `flink-jobmanager`

## Quick Start Script

For convenience, you can use the automated setup script:

```bash
./setup-complete-environment.sh
```

## Cleanup

To stop everything:

```bash
# Stop Spring Boot (Ctrl+C or)
pkill -f DemoApplication

# Stop Flink
podman stop sql-gateway flink-taskmanager-1 flink-jobmanager
podman rm sql-gateway flink-taskmanager-1 flink-jobmanager

# Stop Kafka
podman stop kafka zookeeper
podman rm kafka zookeeper

# Remove networks (optional)
podman network rm flink-network kafka_default
```

## Next Steps

Once setup is complete:

1. **Query Kafka topics** with Flink SQL
2. **Transform data** and write to new topics
3. **Aggregate** data in time windows
4. **Monitor** with Flink web UI: http://localhost:8081

See `QUERY_TO_KAFKA_GUIDE.md` for examples of querying and writing to Kafka.

## Files Reference

- `flink-kafka-table-working.sql` - CREATE TABLE for reading Kafka
- `flink-query-to-kafka-simple.sql` - Example: Query and write to Kafka
- `test-kafka-data-flow.sh` - Test end-to-end data flow
- `fix-sql-gateway-connection-permanent.sh` - Fix SQL Gateway connection
- `fix-kafka-port-mapping.sh` - Fix Kafka port mapping

## Support

If you encounter issues:

1. Check component logs: `podman logs <container-name>`
2. Verify network connectivity: `podman network inspect <network-name>`
3. Check component status: `podman ps`
4. Review troubleshooting section above

