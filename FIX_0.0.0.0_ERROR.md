# Fix: Connection Refused to 0.0.0.0:8081

## The Problem

You're getting this error:
```
java.net.ConnectException: Connection refused: /0.0.0.0:8081
```

## Root Cause

The SQL Gateway is trying to connect to `0.0.0.0:8081` instead of the actual Job Manager address. 

**`0.0.0.0` is a bind address** (meaning "listen on all interfaces"), **not a connect address**. You cannot connect TO `0.0.0.0` - it's not a valid destination.

The SQL Gateway is reading `rest.address: 0.0.0.0` from the config and incorrectly trying to use it as a connection address.

## The Fix

Set the REST address to the Job Manager hostname, not `0.0.0.0`:

```bash
podman stop sql-gateway
podman rm sql-gateway

podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager
jobmanager.rpc.port=6123
rest.address=flink-jobmanager
rest.port=8081" \
  -p 8083:8083 \
  flink:1.17.2-scala_2.12 \
  bash -c 'bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083'
```

**Key changes:**
- `rest.address=flink-jobmanager` (not `0.0.0.0`)
- `jobmanager.rpc.address=flink-jobmanager` (for RPC connection)
- Both networks connected (flink-network and kafka_default)

## Why This Happens

The Flink config file has:
```
rest.address: 0.0.0.0
```

This means "bind the REST API to all interfaces" (so it's accessible from outside the container). But the SQL Gateway is incorrectly trying to use this as a connection address.

## Alternative: Use Gateway Mode (Bypasses This Issue)

If the above doesn't work, use gateway mode which doesn't rely on these config settings:

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083
```

Gateway mode connects to the SQL Gateway REST API directly, which then handles the Job Manager connection internally.

## Verify the Fix

After restarting, test:

```bash
# Check SQL Gateway
curl http://localhost:8083/info

# Test query
./use-flink-rest-api.sh "SELECT 'hello world';"

# Check logs for errors
podman logs sql-gateway --tail 20 | grep -i "0.0.0.0\|connection refused"
```

If you still see `0.0.0.0:8081` in the logs, the config isn't being applied. Try the gateway mode approach instead.

## Summary

- **Problem**: SQL Gateway trying to connect to `0.0.0.0:8081` (invalid)
- **Solution**: Set `rest.address=flink-jobmanager` in FLINK_PROPERTIES
- **Workaround**: Use gateway mode which bypasses this config

