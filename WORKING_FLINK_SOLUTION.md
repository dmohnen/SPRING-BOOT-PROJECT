# Working Solution for Flink SQL Client

## The Problem

The SQL Client in `embedded` mode can't connect because:
- The `flink-conf.yaml` has `jobmanager.rpc.address: 72546fbcbba4` (container ID) instead of `flink-jobmanager`
- The configuration file keeps getting reset
- Embedded mode tries to connect directly to Job Manager

## Working Solutions

### Solution 1: Use REST API (Most Reliable)

The REST API works and bypasses the SQL Client connection issues:

```bash
# Create session (note: use "sessionName" not "session_name")
SESSION_ID=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{"sessionName": "my-session"}' | \
  python3 -c "import sys, json; print(json.load(sys.stdin)['sessionHandle'])")

# Execute query
curl -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "SELECT '\''hello world'\''"}'
```

Or use the helper script:
```bash
./use-flink-rest-api.sh "SELECT 'hello world';"
```

### Solution 2: Use Gateway Mode (If Available)

Try gateway mode with correct format (host:port, not http://):

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083
```

### Solution 3: Fix Embedded Mode (If Needed)

If you really need embedded mode, you need to:

1. **Stop SQL Gateway**
2. **Fix the config file permanently** (it might be in a volume or gets reset)
3. **Or set environment variable when starting:**

```bash
podman stop sql-gateway
podman rm sql-gateway

podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -e FLINK_PROPERTIES="jobmanager.rpc.address=flink-jobmanager" \
  -p 8083:8083 \
  flink:1.17.2-scala_2.12 \
  bash -c "bin/sql-gateway.sh start --foreground"
```

## Recommended Approach

**Use REST API** - it's the most reliable and doesn't depend on SQL Client configuration:

```bash
# Quick test
./use-flink-rest-api.sh "SELECT 'hello world';"

# For Kafka queries
./use-flink-rest-api.sh "SELECT * FROM user_actions LIMIT 10;"
```

## Why REST API Works

- Bypasses SQL Client connection issues
- Connects directly to SQL Gateway (which is working)
- SQL Gateway handles the Job Manager connection internally
- More reliable for automation

## Example: Complete Workflow with REST API

```bash
# 1. Create session
SESSION_ID=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{"sessionName": "kafka-session"}' | \
  python3 -c "import sys, json; print(json.load(sys.stdin)['sessionHandle'])")

# 2. Create table
curl -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{
    "statement": "CREATE TABLE user_actions (`user` STRING, actions ARRAY<STRING>, `timestamp` BIGINT) WITH ('\''connector'\'' = '\''kafka'\'', '\''topic'\'' = '\''user-actions'\'', '\''properties.bootstrap.servers'\'' = '\''kafka:9092'\'', '\''properties.group.id'\'' = '\''flink-sql-consumer'\'', '\''format'\'' = '\''json'\'')"
  }'

# 3. Query data
curl -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "SELECT * FROM user_actions LIMIT 10"}'
```

