# Fix: Connection Refused - Flink Task Managers to Kafka

## Problem

When running `SELECT * FROM user_actions`, you get:
```
java.net.ConnectException: Connection refused
```

## Root Cause

The **Task Managers** (which actually execute the Flink jobs) were not connected to the `kafka_default` network. Only the SQL Gateway and Job Manager were connected, but the Task Managers need network access to Kafka to read data.

## Solution

Connect all Task Managers to the Kafka network:

```bash
podman network connect kafka_default flink-taskmanager-1
podman network connect kafka_default flink-taskmanager-2
podman network connect kafka_default flink-taskmanager-3

# Restart task managers to apply network changes
podman restart flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3
```

## Verify Fix

After connecting and restarting, verify:

```bash
# Check task manager can resolve Kafka
podman exec flink-taskmanager-1 getent hosts kafka

# Should show: 10.89.1.15 kafka.dns.podman

# Check task manager is on both networks
podman inspect flink-taskmanager-1 | grep -A 10 "Networks"
```

Should show both:
- `flink-network` (for Flink cluster communication)
- `kafka_default` (for Kafka access)

## Why This Happens

Flink architecture:
- **SQL Gateway**: Receives SQL queries
- **Job Manager**: Coordinates jobs
- **Task Managers**: Actually execute tasks and read from Kafka

When you run a SELECT query:
1. SQL Gateway receives the query
2. Job Manager creates a job graph
3. **Task Managers execute the job and need to connect to Kafka**

If Task Managers can't reach Kafka, you get "Connection refused".

## Complete Network Setup

For Flink to work with Kafka, ALL containers need Kafka network access:

```bash
# Connect all Flink containers to Kafka network
podman network connect kafka_default sql-gateway
podman network connect kafka_default flink-jobmanager
podman network connect kafka_default flink-taskmanager-1
podman network connect kafka_default flink-taskmanager-2
podman network connect kafka_default flink-taskmanager-3

# Restart to apply
podman restart sql-gateway flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3
```

## Alternative: Use IP Address Instead of Hostname

If you still get connection refused even after connecting networks, try using Kafka's IP address directly:

```sql
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = '10.89.1.15:9092',  -- Use IP instead of 'kafka:9092'
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json'
);
```

To find Kafka's IP:
```bash
podman inspect kafka | grep -A 3 "IPAddress" | grep "10\."
```

## Test After Fix

```sql
-- This should now work
SELECT * FROM user_actions LIMIT 10;
```

## Troubleshooting

If still getting connection refused:

1. **Verify network connections:**
   ```bash
   for container in sql-gateway flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3; do
     echo "=== $container ==="
     podman inspect $container | grep -A 10 "Networks" | grep -E "kafka_default|flink-network"
   done
   ```

2. **Test connectivity from task manager:**
   ```bash
   podman exec flink-taskmanager-1 getent hosts kafka
   ```

3. **Check Kafka is running:**
   ```bash
   podman ps | grep kafka
   ```

4. **Check Flink job logs:**
   ```bash
   podman logs flink-taskmanager-1 --tail 50 | grep -i kafka
   ```

