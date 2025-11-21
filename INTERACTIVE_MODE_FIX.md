# Fix: Interactive Mode Connection Refused

## The Problem

When using Flink SQL Client in interactive mode, you get:
```
Connection refused: /0.0.0.0:8081
Caused by: java.net.ConnectException: Connection refused
```

## Root Cause

The interactive SQL Client, even when using gateway mode, may still try to connect directly to the Job Manager if:
1. The SQL Gateway's internal `flink-conf.yaml` has `rest.address: 0.0.0.0`
2. The config file overrides JVM system properties
3. The SQL Client in gateway mode still reads some Flink config

## The Solution

### Step 1: Fix the SQL Gateway Config (Permanent Fix)

The SQL Gateway's `flink-conf.yaml` must have the correct Job Manager address:

```bash
# Get Job Manager IP
JM_IP=$(podman inspect flink-jobmanager | \
    python3 -c "import sys, json; \
    print(json.load(sys.stdin)[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

# Fix the config file inside the container
podman exec sql-gateway bash -c \
  "sed -i 's/^rest.address:.*/rest.address: $JM_IP/' /opt/flink/conf/flink-conf.yaml && \
   sed -i 's/^jobmanager.rpc.address:.*/jobmanager.rpc.address: flink-jobmanager/' /opt/flink/conf/flink-conf.yaml"

# Restart SQL Gateway to apply changes
podman restart sql-gateway
sleep 10
```

### Step 2: Use Gateway Mode Correctly

Always use **gateway mode** for interactive sessions, not embedded mode:

```bash
# Correct: Use gateway mode
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083

# Wrong: Don't use embedded mode (it bypasses SQL Gateway)
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh embedded
```

### Step 3: Verify It Works

```bash
# Test a simple query
podman exec sql-gateway bash -c \
  'echo "SELECT '\''hello world'\'';" | /opt/flink/bin/sql-client.sh gateway -e localhost:8083' 2>&1 | head -20
```

If you see results (not connection errors), it's working.

## Quick Fix Script

Run this to fix the SQL Gateway config and restart it:

```bash
#!/bin/bash
# Fix SQL Gateway config for interactive mode

JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | \
    python3 -c "import sys, json; \
    print(json.load(sys.stdin)[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

if [ -z "$JM_IP" ]; then
    echo "Error: Could not get Job Manager IP"
    exit 1
fi

echo "Job Manager IP: $JM_IP"
echo "Fixing SQL Gateway config..."

podman exec sql-gateway bash -c \
  "sed -i 's/^rest.address:.*/rest.address: $JM_IP/' /opt/flink/conf/flink-conf.yaml 2>/dev/null && \
   sed -i 's/^jobmanager.rpc.address:.*/jobmanager.rpc.address: flink-jobmanager/' /opt/flink/conf/flink-conf.yaml 2>/dev/null && \
   echo 'Config updated:' && \
   grep -E 'rest.address|jobmanager.rpc.address' /opt/flink/conf/flink-conf.yaml | head -2"

echo "Restarting SQL Gateway..."
podman restart sql-gateway
sleep 10

echo "Testing..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ SQL Gateway is running"
    echo ""
    echo "Now try interactive mode:"
    echo "  podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083"
else
    echo "✗ SQL Gateway is not responding"
    echo "Check logs: podman logs sql-gateway"
fi
```

## Alternative: Recreate SQL Gateway with Correct Config

If the above doesn't work, recreate the SQL Gateway using the reliable startup script:

```bash
./start-sql-gateway-reliable.sh
```

This script ensures the config is correct from the start.

## Using Interactive Mode

Once fixed, connect interactively:

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083
```

Then you can run SQL commands:

```sql
Flink SQL> SELECT 'hello world';
Flink SQL> SHOW TABLES;
Flink SQL> CREATE TABLE user_actions (...);
Flink SQL> SELECT * FROM user_actions;
Flink SQL> QUIT;
```

## Troubleshooting

### Still Getting Connection Refused?

1. **Check config is updated:**
   ```bash
   podman exec sql-gateway cat /opt/flink/conf/flink-conf.yaml | grep -E "rest.address|jobmanager.rpc.address"
   ```
   Should show `rest.address: <JM_IP>` not `rest.address: 0.0.0.0`

2. **Check SQL Gateway logs:**
   ```bash
   podman logs sql-gateway --tail 30 | grep -i "connection refused\|0.0.0.0:8081"
   ```

3. **Verify Job Manager is reachable:**
   ```bash
   podman exec sql-gateway bash -c 'timeout 2 bash -c "</dev/tcp/flink-jobmanager/8081" && echo "OK" || echo "FAILED"'
   ```

4. **Make sure you're using gateway mode:**
   - ✅ `sql-client.sh gateway -e localhost:8083`
   - ❌ `sql-client.sh embedded`

## Summary

- **Problem**: Interactive mode trying to connect to `0.0.0.0:8081`
- **Solution**: Fix `rest.address` in SQL Gateway's `flink-conf.yaml` and use gateway mode
- **Use**: `sql-client.sh gateway -e localhost:8083` (not embedded mode)
- **Script**: Use `./start-sql-gateway-reliable.sh` to ensure correct setup

