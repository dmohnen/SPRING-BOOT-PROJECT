# Complete Fix for Flink SQL Connection Issues

## The Root Problem

The SQL Gateway keeps trying to connect to the wrong Job Manager address because:
1. The `flink-conf.yaml` file has `jobmanager.rpc.address: 89863ef4b7c5` (container ID)
2. Environment variables don't always override the config file
3. The config file gets reset or cached

## Complete Solution

### Step 1: Ensure Job Manager is Running

```bash
podman start flink-jobmanager
# Wait 10-15 seconds for it to fully start
sleep 10
curl http://localhost:8081/overview
```

### Step 2: Recreate SQL Gateway with Correct Config

Stop and remove the existing SQL Gateway:

```bash
podman stop sql-gateway
podman rm sql-gateway
```

Start with correct configuration (using direct IP to avoid hostname resolution issues):

```bash
# Get Job Manager IP
JM_IP=$(podman inspect flink-jobmanager | python3 -c "import sys, json; print(json.load(sys.stdin)[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

# Start SQL Gateway with direct IP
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

**Note**: Using `flink:latest` (2.1.1) to match Job Manager version. The direct IP (`$JM_IP`) ensures connection even if hostname resolution has issues.

### Step 3: Verify Everything Works

```bash
# Check SQL Gateway
curl http://localhost:8083/info

# Check Job Manager
curl http://localhost:8081/overview

# Test query via REST API
./use-flink-rest-api.sh "SELECT 'hello world';"
```

## Why This Works

1. **Environment Variable**: `FLINK_PROPERTIES` sets the Job Manager address before the config file is read
2. **Network Connections**: Both networks ensure connectivity to Flink cluster and Kafka
3. **Fresh Start**: Removing and recreating avoids cached config issues

## Alternative: Use Gateway Mode (Bypasses Config Issues)

If the above doesn't work, use gateway mode which doesn't rely on the config file:

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083
```

This connects directly to the SQL Gateway REST API, which handles Job Manager connections internally.

## Troubleshooting

### Still Getting Connection Refused?

1. **Check Job Manager is running:**
   ```bash
   podman ps | grep jobmanager
   curl http://localhost:8081/overview
   ```

2. **Check SQL Gateway can resolve Job Manager:**
   ```bash
   podman exec sql-gateway getent hosts flink-jobmanager
   ```

3. **Check both are on same network:**
   ```bash
   podman inspect sql-gateway | grep -A 5 Networks
   podman inspect flink-jobmanager | grep -A 5 Networks
   ```

4. **Check logs:**
   ```bash
   podman logs sql-gateway --tail 50 | grep -i error
   podman logs flink-jobmanager --tail 50 | grep -i error
   ```

### Quick Fix Script

Use the helper script:
```bash
./fix-sql-gateway-connection.sh
```

This automates all the steps above.

## Summary

The issue is the SQL Gateway config pointing to the wrong Job Manager address. The solution is to:
1. Recreate SQL Gateway with environment variable override
2. Or use gateway mode which bypasses the config
3. Or use REST API directly

