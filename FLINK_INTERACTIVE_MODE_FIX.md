# Why Interactive Mode Doesn't Work

## The Problem

When you try to use Flink SQL Client in interactive mode:
```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh embedded
```

You get connection errors because:

## Root Cause

1. **Wrong Job Manager Address**: The `flink-conf.yaml` has:
   ```
   jobmanager.rpc.address: 72546fbcbba4
   ```
   This is the SQL Gateway's own container ID, not the Job Manager hostname.

2. **Configuration Persistence**: Even when we fix the config file, it gets reset or the container reads a cached version.

3. **Embedded Mode Behavior**: `embedded` mode tries to connect directly to the Job Manager using the config file, bypassing the SQL Gateway.

## Why Gateway Mode Works

Gateway mode (`gateway -e localhost:8083`) works because:
- It connects to the SQL Gateway REST API (which is working)
- The SQL Gateway handles the Job Manager connection internally
- It doesn't rely on the `flink-conf.yaml` jobmanager.rpc.address setting

## Solutions

### Solution 1: Use Gateway Mode (Recommended for Interactive)

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083
```

This gives you full interactive mode and works reliably.

### Solution 2: Fix Embedded Mode Configuration

To make embedded mode work, you need to permanently fix the configuration:

```bash
# Stop SQL Gateway
podman stop sql-gateway

# Fix the config (the file might be in a volume, so this might not persist)
podman exec sql-gateway sed -i 's/jobmanager.rpc.address:.*/jobmanager.rpc.address: flink-jobmanager/' /opt/flink/conf/flink-conf.yaml

# Or set via environment variable when starting
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager" \
  -p 8083:8083 \
  flink:1.17.2-scala_2.12 \
  bash -c "bin/sql-gateway.sh start --foreground"

# Start SQL Gateway
podman start sql-gateway
```

However, this often doesn't work because:
- The config file might be in a volume that resets
- The container might cache the config
- The SQL Gateway process might have already read the config

### Solution 3: Use REST API (For Scripts)

For non-interactive use, REST API is most reliable:
```bash
./use-flink-rest-api.sh "SELECT 'hello world';"
```

## Why This Happens

The SQL Gateway container was likely started with a default configuration that uses the container's own ID as the Job Manager address. This is a common issue when containers are started without proper network configuration.

## Recommended Approach

**Use Gateway Mode for Interactive Sessions:**

```bash
# This works and gives you full interactive mode
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083
```

Once connected, you can:
- Run queries interactively
- Use all SQL Client features
- Get tab completion
- Use command history

## Testing Interactive Mode

Try this to verify gateway mode works interactively:

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083
```

Then in the SQL client:
```sql
Flink SQL> SELECT 'hello world';
Flink SQL> HELP;
Flink SQL> SHOW TABLES;
Flink SQL> QUIT;
```

## Summary

- **Embedded mode** doesn't work because of config issues
- **Gateway mode** works perfectly for interactive use
- **REST API** works for scripts/automation

Use gateway mode - it's the best solution for interactive SQL work!

