# Fix: SQL Client Connection Refused

## Problem

When running even simple queries like `SELECT 'hello world';` in Flink SQL Client, you get:
```
java.net.ConnectException: Connection refused
```

## Root Cause

The SQL Gateway/SQL Client is trying to connect to the Flink Job Manager, but:
1. The Job Manager address is misconfigured
2. The SQL Gateway can't reach the Job Manager
3. The SQL Client is using the wrong connection mode

## Solutions

### Solution 1: Use SQL Gateway Mode (Recommended)

Instead of using `sql-client.sh embedded`, connect to the SQL Gateway:

```bash
# Connect to SQL Gateway (not embedded mode)
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e http://localhost:8083
```

Or if that doesn't work, try:

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e http://sql-gateway:8083
```

### Solution 2: Fix Job Manager Address

The SQL Gateway needs to know where the Job Manager is. Check and fix:

```bash
# Check current configuration
podman exec sql-gateway cat /opt/flink/conf/flink-conf.yaml | grep jobmanager

# The jobmanager.rpc.address should be 'flink-jobmanager', not a container ID
```

If it's wrong, you may need to:
1. Set environment variable when starting SQL Gateway
2. Or modify the flink-conf.yaml file

### Solution 3: Use REST API Directly

Bypass the SQL Client and use REST API:

```bash
# Create session
SESSION_ID=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{"session_name": "test-session"}' | \
  python3 -c "import sys, json; print(json.load(sys.stdin)['session_handle'])")

# Execute query
curl -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "SELECT '\''hello world'\''"}'
```

### Solution 4: Check Network Connectivity

Verify SQL Gateway can reach Job Manager:

```bash
# Test connectivity
podman exec sql-gateway getent hosts flink-jobmanager

# Should show Job Manager IP addresses

# Test port connectivity (if bash supports /dev/tcp)
podman exec sql-gateway sh -c "timeout 2 bash -c 'echo > /dev/tcp/flink-jobmanager/6123' 2>&1" && echo "Port 6123 reachable"
```

### Solution 5: Restart SQL Gateway with Correct Configuration

If the configuration is wrong, restart with environment variables:

```bash
# Stop SQL Gateway
podman stop sql-gateway

# Start with correct Job Manager address
podman start sql-gateway

# Or if you need to recreate:
podman run -d \
  --name sql-gateway \
  --network flink-network \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager" \
  -p 8083:8083 \
  flink:1.17.2-scala_2.12 \
  bash -c bin/sql-gateway.sh start
```

## Quick Diagnostic

Run this to check the setup:

```bash
echo "1. Job Manager accessible?"
curl -s http://localhost:8081/overview > /dev/null && echo "   ✓ Yes" || echo "   ✗ No"

echo "2. SQL Gateway accessible?"
curl -s http://localhost:8083/info > /dev/null && echo "   ✓ Yes" || echo "   ✗ No"

echo "3. SQL Gateway can resolve Job Manager?"
podman exec sql-gateway getent hosts flink-jobmanager > /dev/null && echo "   ✓ Yes" || echo "   ✗ No"

echo "4. Both on same network?"
SQL_NET=$(podman inspect sql-gateway | grep -A 5 "Networks" | grep -o '"[^"]*":' | head -1)
JM_NET=$(podman inspect flink-jobmanager | grep -A 5 "Networks" | grep -o '"[^"]*":' | head -1)
[ "$SQL_NET" = "$JM_NET" ] && echo "   ✓ Yes ($SQL_NET)" || echo "   ✗ No (SQL: $SQL_NET, JM: $JM_NET)"
```

## Most Likely Fix

Try **Solution 1** first - use gateway mode instead of embedded:

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e http://localhost:8083
```

If that doesn't work, the SQL Gateway might not be properly configured. Check the logs:

```bash
podman logs sql-gateway --tail 50 | grep -i error
```

