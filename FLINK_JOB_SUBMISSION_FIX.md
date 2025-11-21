# Fix: Flink JobSubmissionException

## Common Causes

### 1. Missing Kafka Connector on Task Managers

The Kafka connector JAR must be present on **all** Flink containers:
- SQL Gateway
- Job Manager
- **All Task Managers**

**Fix:**
```bash
# Copy connector to all task managers
podman cp flink-sql-connector-kafka-1.17.2.jar flink-taskmanager-1:/opt/flink/lib/
podman cp flink-sql-connector-kafka-1.17.2.jar flink-taskmanager-2:/opt/flink/lib/
podman cp flink-sql-connector-kafka-1.17.2.jar flink-taskmanager-3:/opt/flink/lib/

# Restart task managers
podman restart flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3
```

### 2. Task Managers Not Connected to Job Manager

**Check:**
```bash
curl http://localhost:8081/taskmanagers
```

Should show all 3 task managers.

**Fix:**
- Ensure task managers are on the same network as job manager
- Check task manager logs for connection errors
- Restart task managers

### 3. Insufficient Resources

**Check:**
```bash
curl http://localhost:8081/overview
```

**Fix:**
- Increase task manager memory
- Reduce parallelism
- Check available slots: `curl http://localhost:8081/taskmanagers`

### 4. Network Connectivity Issues

Task managers can't reach:
- Job manager
- Kafka
- Other external dependencies

**Fix:**
- Verify network connections (we already bridged to kafka_default)
- Test connectivity from task managers

### 5. Configuration Mismatch

**Check Flink configuration:**
```bash
podman exec flink-jobmanager cat /opt/flink/conf/flink-conf.yaml | grep -i jobmanager
```

**Common issues:**
- Job manager address incorrect
- Port conflicts
- Memory settings too high

## Diagnostic Steps

### Step 1: Verify Kafka Connector on All Containers

```bash
# Check all containers
for container in sql-gateway flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3; do
  echo "=== $container ==="
  podman exec $container ls /opt/flink/lib/ | grep -i kafka || echo "KAFKA CONNECTOR MISSING!"
done
```

### Step 2: Check Task Manager Status

```bash
# Check if task managers are registered
curl -s http://localhost:8081/taskmanagers | jq '.taskmanagers | length'

# Should return 3
```

### Step 3: Check Available Slots

```bash
curl -s http://localhost:8081/taskmanagers | jq '.taskmanagers[].slotsNumber'
```

### Step 4: Check Logs for Specific Errors

```bash
# Job Manager logs
podman logs flink-jobmanager --tail 100 | grep -i -E "error|exception|failed"

# Task Manager logs
podman logs flink-taskmanager-1 --tail 100 | grep -i -E "error|exception|failed"

# SQL Gateway logs
podman logs sql-gateway --tail 100 | grep -i -E "error|exception|failed|job"
```

### Step 5: Test Job Submission with Simple Query

Try a simple query first to isolate the issue:

```sql
-- Simple test without Kafka
CREATE TABLE test_table (
    id INT,
    name STRING
) WITH (
    'connector' = 'values',
    'data-id' = 'test-data'
);

SELECT * FROM test_table;
```

## Quick Fix Script

```bash
#!/bin/bash
# Quick fix for JobSubmissionException

echo "1. Checking Kafka connector on all containers..."
for container in sql-gateway flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3; do
    if ! podman exec $container ls /opt/flink/lib/ | grep -q kafka; then
        echo "   Missing on $container - will copy..."
        # Assuming connector is in current directory
        if [ -f flink-sql-connector-kafka-1.17.2.jar ]; then
            podman cp flink-sql-connector-kafka-1.17.2.jar $container:/opt/flink/lib/
        else
            echo "   ERROR: flink-sql-connector-kafka-1.17.2.jar not found!"
        fi
    else
        echo "   ✓ Found on $container"
    fi
done

echo ""
echo "2. Restarting Flink cluster..."
podman restart flink-jobmanager flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3 sql-gateway

echo ""
echo "3. Waiting for cluster to start..."
sleep 10

echo ""
echo "4. Checking task manager status..."
curl -s http://localhost:8081/taskmanagers | jq '.taskmanagers | length' && echo " task managers registered"

echo ""
echo "Done! Try your query again."
```

## Most Common Causes (Based on Your Setup)

Since your diagnostics show:
- ✅ Kafka connector on all containers
- ✅ 3 task managers registered
- ✅ 3 free slots available
- ✅ Network connectivity to Kafka

The issue is likely one of these:

### A. Job Graph Serialization Issue

The job graph might be failing to serialize/deserialize. Try:

1. **Simplify your CREATE TABLE statement** - But keep group.id (it's required):
```sql
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json'
);
```

**Important:** `properties.group.id` is **REQUIRED** when using startup modes like 'earliest-offset' or 'latest-offset'. Without it, you'll get: "Property group.id is required when using committed offset for offsets initializer"

2. **Check for classpath conflicts** - Ensure all containers have the same connector version

### B. Network Issue During Job Execution

Even though containers can resolve `kafka`, the actual connection during job execution might fail.

**Test:**
```bash
# From a task manager, test Kafka connection
podman exec flink-taskmanager-1 sh -c "timeout 2 bash -c 'cat < /dev/null > /dev/tcp/kafka/9092' 2>&1" || echo "Connection test"
```

### C. Resource Constraints

Check if there are enough resources:
```bash
curl -s http://localhost:8081/overview | python3 -m json.tool
```

## Most Likely Fix

Based on the error, the most common cause is **missing Kafka connector on task managers**. 

Run this:

```bash
# Download connector if not already done
cd /tmp
wget https://repo.maven.apache.org/maven2/org/apache/flink/flink-sql-connector-kafka/1.17.2/flink-sql-connector-kafka-1.17.2.jar

# Copy to all task managers
podman cp flink-sql-connector-kafka-1.17.2.jar flink-taskmanager-1:/opt/flink/lib/
podman cp flink-sql-connector-kafka-1.17.2.jar flink-taskmanager-2:/opt/flink/lib/
podman cp flink-sql-connector-kafka-1.17.2.jar flink-taskmanager-3:/opt/flink/lib/

# Restart
podman restart flink-taskmanager-1 flink-taskmanager-2 flink-taskmanager-3 sql-gateway
```

Wait 10-15 seconds for containers to restart, then try your query again.

