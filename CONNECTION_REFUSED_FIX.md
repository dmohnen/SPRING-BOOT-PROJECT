# Fix: Connection Refused Error

## The Issue

You're seeing `Connection refused: /0.0.0.0:8081` errors in the SQL Gateway logs, but queries might still be working.

## Understanding the Error

The SQL Gateway may show connection refused errors in logs, but if you see:
- `Successfully submitted job` messages
- Jobs with status `FINISHED` in the Job Manager
- Query operations returning `operationHandle`

Then **queries are actually working**. The connection refused errors are often from:
1. Initial connection attempts before the Job Manager is fully ready
2. Retry logic during startup
3. Background health checks

## The Solution

Use the direct IP address of the Job Manager instead of relying on hostname resolution:

```bash
# Get Job Manager IP
JM_IP=$(podman inspect flink-jobmanager | \
    python3 -c "import sys, json; \
    print(json.load(sys.stdin)[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

# Start SQL Gateway with direct IP
podman stop sql-gateway 2>/dev/null
podman rm sql-gateway 2>/dev/null

podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:latest \
  bash -c "bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083 \
           -Djobmanager.rpc.address=flink-jobmanager \
           -Drest.address=$JM_IP \
           -Drest.port=8081"
```

## Quick Fix Script

Use the reliable startup script:

```bash
./start-sql-gateway-reliable.sh
```

This script:
1. Checks Job Manager is running
2. Gets the Job Manager IP address
3. Starts SQL Gateway with correct configuration
4. Tests query execution
5. Reports any issues

## Verify It's Working

Even if you see connection refused errors, check if queries actually work:

```bash
# Test query
./use-flink-rest-api.sh "SELECT 'hello world';"

# Check for successful submissions
podman logs sql-gateway --tail 50 | grep "Successfully submitted"

# Check job status
curl -s http://localhost:8081/jobs | python3 -c \
  "import sys, json; \
   jobs = json.load(sys.stdin).get('jobs', []); \
   print('Recent jobs:', [j['status'] for j in jobs[-5:]])"
```

## If Queries Still Fail

1. **Check Job Manager is accessible:**
   ```bash
   curl http://localhost:8081/overview
   podman exec sql-gateway bash -c 'timeout 2 bash -c "</dev/tcp/flink-jobmanager/8081"'
   ```

2. **Check networks:**
   ```bash
   podman network inspect flink-network | grep -A 3 "sql-gateway\|flink-jobmanager"
   ```

3. **Check versions match:**
   ```bash
   curl -s http://localhost:8081/overview | python3 -c "import sys, json; print('JM:', json.load(sys.stdin).get('flink-version'))"
   curl -s http://localhost:8083/info | python3 -c "import sys, json; print('SG:', json.load(sys.stdin).get('version'))"
   ```

4. **Restart everything:**
   ```bash
   podman restart flink-jobmanager
   sleep 10
   ./start-sql-gateway-reliable.sh
   ```

## Summary

- **Problem**: Connection refused to `0.0.0.0:8081`
- **Solution**: Use direct Job Manager IP address via `-Drest.address=$JM_IP`
- **Note**: Some connection refused errors in logs are normal during startup/retries
- **Verify**: Check for "Successfully submitted" messages and `FINISHED` jobs

