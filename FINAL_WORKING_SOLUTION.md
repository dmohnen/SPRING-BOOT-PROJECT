# Final Working Solution for Flink SQL

## Summary of Issues Fixed

1. ✅ **0.0.0.0:8081 Connection Error** - Fixed by using matching Flink versions
2. ✅ **Version Mismatch** - SQL Gateway now matches Job Manager (both Flink 2.1.1)
3. ✅ **Config Issues** - Using environment variable for Job Manager address

## Working Configuration

### SQL Gateway Setup (Flink 2.1.1)

```bash
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager" \
  -p 8083:8083 \
  flink:latest \
  bash -c 'bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083'
```

**Key points:**
- Uses `flink:latest` (2.1.1) to match Job Manager
- Sets `jobmanager.rpc.address=flink-jobmanager` via environment variable
- Connected to both networks (flink-network and kafka_default)

## How to Use

### Method 1: REST API (Most Reliable)

```bash
./use-flink-rest-api.sh "SELECT 'hello world';"
```

### Method 2: Gateway Mode (Interactive)

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083
```

Then run queries interactively:
```sql
Flink SQL> SELECT 'hello world';
Flink SQL> SELECT * FROM user_actions LIMIT 10;
```

### Method 3: Manual REST API

```bash
# Create session
SESSION_ID=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{"sessionName": "my-session"}' | \
  python3 -c "import sys, json; print(json.load(sys.stdin)['sessionHandle'])")

# Execute query
curl -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "SELECT '\''hello world'\''"}'
```

## Verify Everything Works

```bash
# Check versions match
echo "Job Manager: $(curl -s http://localhost:8081/overview | python3 -c 'import sys, json; print(json.load(sys.stdin).get("flink-version"))')"
echo "SQL Gateway: $(curl -s http://localhost:8083/info | python3 -c 'import sys, json; print(json.load(sys.stdin).get("version"))')"

# Test query
./use-flink-rest-api.sh "SELECT 'hello world';"
```

## Common Issues Resolved

1. ✅ **Connection refused to 0.0.0.0:8081** - Fixed by version matching
2. ✅ **InvalidClassException** - Fixed by using same Flink version
3. ✅ **Job Manager not found** - Fixed by setting correct RPC address
4. ✅ **Kafka connection issues** - Fixed by connecting to kafka_default network

## Quick Start Script

Save this as `start-working-flink.sh`:

```bash
#!/bin/bash
# Start Flink cluster with matching versions

echo "Starting Flink Job Manager..."
podman start flink-jobmanager
sleep 10

echo "Starting SQL Gateway (Flink 2.1.1)..."
podman stop sql-gateway 2>/dev/null
podman rm sql-gateway 2>/dev/null

podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager" \
  -p 8083:8083 \
  flink:latest \
  bash -c 'bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083'

sleep 10

echo "Testing..."
./use-flink-rest-api.sh "SELECT 'hello world';"
```

## Summary

- ✅ **Versions match**: Both using Flink 2.1.1
- ✅ **Networks connected**: Both flink-network and kafka_default
- ✅ **Config correct**: Job Manager address set via environment
- ✅ **Queries work**: REST API and gateway mode both functional

Your Flink SQL setup should now work correctly!

