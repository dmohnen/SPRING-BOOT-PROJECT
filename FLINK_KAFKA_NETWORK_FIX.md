# Fix: Connection Refused - Flink to Kafka

## Problem
Flink SQL Gateway and Kafka are on different Docker networks, so they can't communicate.

- Kafka is on: `kafka_default` network
- Flink is on: `flink-network` network

## Solutions

### Solution 1: Connect Flink to Kafka's Network (Recommended)

Connect the SQL Gateway container to the Kafka network:

```bash
podman network connect kafka_default sql-gateway
podman network connect kafka_default flink-jobmanager
podman network connect kafka_default flink-taskmanager-1
podman network connect kafka_default flink-taskmanager-2
podman network connect kafka_default flink-taskmanager-3
```

Then restart the Flink containers:
```bash
podman restart sql-gateway flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3
```

After this, use `kafka:9092` in your SQL.

### Solution 2: Use Host Network Access

If Kafka is exposed on `localhost:9092`, you can use the host's IP from the container.

First, find the host's IP that containers can reach:
```bash
# Get the gateway IP of the flink-network
podman network inspect flink-network | grep Gateway
```

Then use that IP in your SQL, or use `host.docker.internal` if on Mac/Windows.

For Linux/Mac, try:
```sql
'properties.bootstrap.servers' = 'host.docker.internal:9092'
```

Or use the actual host IP:
```sql
'properties.bootstrap.servers' = '10.89.0.1:9092'  -- Replace with actual gateway IP
```

### Solution 3: Use Kafka's Actual IP Address

Use Kafka's IP address directly:

```sql
'properties.bootstrap.servers' = '10.89.1.15:9092'
```

But this is fragile - the IP might change when containers restart.

### Solution 4: Connect Kafka to Flink Network

Alternatively, connect Kafka to Flink's network:

```bash
podman network connect flink-network kafka
podman restart kafka
```

Then use `kafka:9092` in your SQL.

## Recommended Approach

**Use Solution 1** - Connect Flink containers to Kafka's network. This is the cleanest approach.

## Updated CREATE TABLE Statement

After fixing the network, use:

```sql
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT,
    proctime AS PROCTIME(),
    rowtime AS TO_TIMESTAMP_LTZ(`timestamp`, 3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json',
    'json.fail-on-missing-field' = 'false',
    'json.ignore-parse-errors' = 'true',
    'scan.startup.mode' = 'earliest-offset'
);
```

## Verify Connection

After applying the fix, test the connection:

```bash
# From SQL Gateway container, test if Kafka is reachable
podman exec sql-gateway sh -c "echo > /dev/tcp/kafka/9092" && echo "Connection OK" || echo "Connection failed"
```

Or simply try creating the table again in Flink SQL Client.

