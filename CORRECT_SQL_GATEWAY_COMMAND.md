# Correct SQL Gateway Command

## Fixed Command

Here's the corrected `podman run` command with all issues fixed:

```bash
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager" \
  -p 8083:8083 \
  flink:1.17.2-scala_2.12 \
  bash -c 'bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083'
```

## Issues Fixed

1. **Dashes**: Changed `—` (em dash) to `--` (double dash) for `--name` and `--network`
2. **Network**: Added `--network kafka_default` so SQL Gateway can reach Kafka
3. **Job Manager Address**: Added `-e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager"` to fix the connection issue
4. **Quotes**: Fixed quote usage in the bash -c command
5. **Line Continuation**: Proper backslash continuation for multi-line command

## What Each Part Does

- `-d`: Run in detached mode (background)
- `--name sql-gateway`: Container name
- `--network flink-network`: Connect to Flink network (for Job Manager)
- `--network kafka_default`: Connect to Kafka network (for Kafka access)
- `-e FLINK_PROPERTIES="..."`: Set Flink configuration via environment variable
- `-p 8083:8083`: Expose SQL Gateway REST API port
- `bash -c '...'`: Run SQL Gateway with proper JVM arguments

## Alternative: Use the Helper Script

Instead of running the command manually, use:

```bash
./start-sql-gateway.sh
```

This script:
- Stops/removes existing container
- Starts with correct configuration
- Tests the connection
- Shows you how to connect

## Verify It Works

After starting, test:

```bash
# Check if it's running
curl http://localhost:8083/info

# Should return: {"productName":"Apache Flink","version":"1.17.2"}

# Connect interactively
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083
```

## If You Need to Recreate

If the container already exists and you want to recreate it:

```bash
# Stop and remove
podman stop sql-gateway
podman rm sql-gateway

# Then run the fixed command above, or use:
./start-sql-gateway.sh
```

