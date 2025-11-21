# Fix: Kafka Connector Not Found

## The Error

```
org.apache.flink.table.api.ValidationException: Could not find any factory for identifier 'kafka' 
that implements 'org.apache.flink.table.factories.DynamicTableFactory' in the classpath.
```

## Root Cause

Flink doesn't include the Kafka connector by default. You need to install it separately.

**Important**: The connector version format changed in Flink 2.x:
- Old format: `flink-sql-connector-kafka-2.1.1.jar`
- New format: `flink-sql-connector-kafka-4.0.1-2.0.jar` (connector version 4.0.1 for Flink 2.0/2.1)

## Solution: Install Kafka Connector

### Quick Fix: Use the Install Script

```bash
./install-kafka-connector-fixed.sh
```

This script:
1. Downloads `flink-sql-connector-kafka-4.0.1-2.0.jar` (for Flink 2.0/2.1)
2. Copies it to `/opt/flink/lib/` in the SQL Gateway container
3. Restarts the SQL Gateway

### Manual Installation

```bash
# Download connector (for Flink 2.0/2.1)
curl -L -o /tmp/flink-sql-connector-kafka-4.0.1-2.0.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/4.0.1-2.0/flink-sql-connector-kafka-4.0.1-2.0.jar

# Copy to container
podman cp /tmp/flink-sql-connector-kafka-4.0.1-2.0.jar \
  sql-gateway:/opt/flink/lib/

# Restart SQL Gateway
podman restart sql-gateway
sleep 10
```

## Connector Version Format

For Flink 2.0/2.1, use connector format: `4.0.1-2.0`
- Connector version: 4.0.1
- Flink version: 2.0.x (compatible with 2.1.x)

For Flink 1.18.x, use: `flink-sql-connector-kafka-3.0.2-1.18.jar`

## Other Solutions

### Option 1: Use Flink 1.18.x (Alternative)

The Kafka connector is available for Flink 1.18.x. If possible, use Flink 1.18.1 which has stable Kafka connector support:

```bash
# Stop current SQL Gateway
podman stop sql-gateway
podman rm sql-gateway

# Start with Flink 1.18.1 (or 1.17.2 which also has connector)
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

# Install Kafka connector for 1.18.1
curl -L -o /tmp/flink-sql-connector-kafka-1.18.1.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/1.18.1/flink-sql-connector-kafka-1.18.1.jar

podman cp /tmp/flink-sql-connector-kafka-1.18.1.jar sql-gateway:/opt/flink/lib/
podman restart sql-gateway
```

**Note:** You'll also need to match the Job Manager version to 1.18.1.

### Option 2: Build from Source (Advanced)

If you need Flink 2.1.1, you may need to build the Kafka connector from source:

```bash
# Clone Flink repository
git clone https://github.com/apache/flink.git
cd flink
git checkout release-2.1

# Build Kafka connector
cd flink-connectors/flink-sql-connector-kafka
mvn clean package -DskipTests

# Copy to container
podman cp target/flink-sql-connector-kafka-*.jar sql-gateway:/opt/flink/lib/
```

### Option 3: Wait for Release

Monitor the Flink download page and Maven Central:
- Apache: https://downloads.apache.org/flink/flink-2.1.1/
- Maven: https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/2.1.1/

### Option 4: Use Universal Connector (If Available)

Check if Flink 2.1.1 includes a universal connector or uses a different package:

```bash
# Check what's already in the container
podman exec sql-gateway ls /opt/flink/lib/ | grep -i connector
podman exec sql-gateway ls /opt/flink/opt/ | grep -i connector
```

## Quick Check: What Connectors Are Available?

Check available Kafka connector versions:

```bash
curl -s "https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/" | \
  grep -o 'href="[0-9]\.[0-9][^"]*' | cut -d'"' -f2 | sort -V
```

## Current Status

- ❌ **Flink 2.1.1**: Kafka connector not available in repositories
- ✅ **Flink 1.18.1**: Kafka connector available
- ✅ **Flink 1.17.2**: Kafka connector available
- ✅ **Flink 2.0.x**: May have connectors (check)

## Recommended Action

**Use Flink 1.18.1** which has proven Kafka connector support:

```bash
# Restart everything with Flink 1.18.1
# (You'll need to match Job Manager version too)
```

Or wait for the Flink 2.1.1 connectors to be published.

## Summary

- **Problem**: Kafka connector for Flink 2.1.1 not available in repositories
- **Solution 1**: Use Flink 1.18.1 or 1.17.2 (has connectors available)
- **Solution 2**: Build connector from source
- **Solution 3**: Wait for official release
- **Check**: Available versions with curl command above

The connector will be available eventually - Flink 2.1.1 is very recent and the ecosystem takes time to catch up.
