# Fix: NoRouteToHostException

## The Error

```
java.net.NoRouteToHostException: No route to host
```

## Root Cause

This error occurs when Flink components (SQL Gateway or Job Manager) cannot reach Kafka. Common causes:

1. **Network Isolation**: Flink containers are on different networks than Kafka
2. **Hostname Resolution**: Cannot resolve `kafka` hostname
3. **Kafka Not Running**: Kafka container is stopped
4. **Wrong Bootstrap Address**: Using wrong hostname/IP in `CREATE TABLE` statement

## Diagnosis

### Step 1: Check Network Connectivity

```bash
# Check if containers are on same networks
podman network inspect flink-network | grep -i kafka
podman network inspect kafka_default | grep -i "sql-gateway\|flink-jobmanager"

# Check if containers can resolve kafka hostname
podman exec sql-gateway getent hosts kafka
podman exec flink-jobmanager getent hosts kafka

# Test TCP connection to Kafka
podman exec sql-gateway bash -c 'timeout 2 bash -c "</dev/tcp/kafka/9092"' && echo "Connection OK" || echo "Connection FAILED"
```

### Step 2: Verify Network Configuration

```bash
# Check SQL Gateway networks
podman inspect sql-gateway | grep -A 10 Networks

# Check Kafka networks
podman inspect kafka | grep -A 10 Networks

# Check Job Manager networks
podman inspect flink-jobmanager | grep -A 10 Networks
```

## Solutions

### Solution 1: Connect Containers to Same Network

Make sure all Flink components and Kafka are on the same network:

```bash
# Get Kafka container name
KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep -i kafka | head -1)

# Connect SQL Gateway to Kafka's network
podman network connect kafka_default sql-gateway 2>/dev/null || echo "Already connected"

# Connect Job Manager to Kafka's network
podman network connect kafka_default flink-jobmanager 2>/dev/null || echo "Already connected"

# Connect Kafka to Flink network (if it exists)
podman network connect flink-network "$KAFKA_CONTAINER" 2>/dev/null || echo "Already connected"

# Restart containers to apply changes
podman restart sql-gateway
podman restart flink-jobmanager
sleep 10
```

### Solution 2: Use Kafka's IP Address Directly

If hostname resolution is failing, use Kafka's IP address:

```bash
# Get Kafka IP address
KAFKA_IP=$(podman inspect kafka | python3 -c "import sys, json; print(json.load(sys.stdin)[0]['NetworkSettings']['Networks'].get('kafka_default', {}).get('IPAddress', 'not found'))")

echo "Kafka IP: $KAFKA_IP"
```

Then use this IP in your `CREATE TABLE` statement:

```sql
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = '$KAFKA_IP:9092',  -- Use IP instead of hostname
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json'
);
```

### Solution 3: Use localhost if Kafka is Exposed

If Kafka is exposed on host port, use `localhost` or `host.docker.internal`:

```sql
'properties.bootstrap.servers' = 'localhost:9092',
-- OR
'properties.bootstrap.servers' = 'host.docker.internal:9092',
```

### Solution 4: Check Kafka is Running

```bash
# Check Kafka container status
podman ps | grep kafka

# Check Kafka logs
podman logs kafka --tail 20

# Verify Kafka is listening on 9092
podman exec kafka netstat -tlnp | grep 9092 || echo "Kafka not listening on 9092"
```

## Quick Fix Script

```bash
#!/bin/bash
# Fix NoRouteToHostException by ensuring all containers are on same networks

echo "=== Fixing NoRouteToHostException ==="
echo ""

# Get container names
KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep -i kafka | head -1)
if [ -z "$KAFKA_CONTAINER" ]; then
    echo "Error: Kafka container not found"
    exit 1
fi

echo "Kafka container: $KAFKA_CONTAINER"
echo ""

# Get Kafka's primary network
KAFKA_NETWORK=$(podman inspect "$KAFKA_CONTAINER" | python3 -c \
  "import sys, json; \
   nets = json.load(sys.stdin)[0]['NetworkSettings']['Networks']; \
   print(list(nets.keys())[0] if nets else 'kafka_default')")

echo "Connecting containers to network: $KAFKA_NETWORK"
echo ""

# Connect SQL Gateway
echo "Connecting SQL Gateway..."
podman network connect "$KAFKA_NETWORK" sql-gateway 2>/dev/null && echo "  ✓ Connected" || echo "  Already connected"

# Connect Job Manager
echo "Connecting Job Manager..."
podman network connect "$KAFKA_NETWORK" flink-jobmanager 2>/dev/null && echo "  ✓ Connected" || echo "  Already connected"

echo ""
echo "Restarting containers..."
podman restart sql-gateway
podman restart flink-jobmanager
sleep 10

echo ""
echo "Testing connectivity..."
if podman exec sql-gateway getent hosts kafka > /dev/null 2>&1; then
    echo "✓ SQL Gateway can resolve 'kafka'"
else
    echo "✗ SQL Gateway cannot resolve 'kafka'"
    echo "  Try using Kafka IP address instead"
fi

if podman exec sql-gateway bash -c 'timeout 2 bash -c "</dev/tcp/kafka/9092"' 2>/dev/null; then
    echo "✓ SQL Gateway can connect to kafka:9092"
else
    echo "✗ SQL Gateway cannot connect to kafka:9092"
    echo "  Check Kafka is running and accessible"
fi

echo ""
echo "=== Done ==="
```

## Summary

- **Error**: `NoRouteToHostException: No route to host`
- **Cause**: Network connectivity issue between Flink and Kafka
- **Solution 1**: Connect all containers to same network
- **Solution 2**: Use Kafka IP address instead of hostname
- **Solution 3**: Verify Kafka is running and accessible
- **Check**: Test connectivity with `getent hosts` and TCP connection test

The most common fix is ensuring all containers are on the same network!

