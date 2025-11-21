# Interactive Mode Connection Refused - Workaround

## The Problem

Even with correct configuration, interactive mode (`sql-client.sh gateway -e localhost:8083`) still shows:
```
[ERROR] Could not execute SQL statement. Reason:
java.net.ConnectException: Connection refused
```

## Root Cause

In Flink 2.1.1, the SQL Gateway's internal configuration for `rest.address` defaults to `0.0.0.0`, and even when set via JVM properties or environment variables, the config file loading mechanism can override it.

When using gateway mode:
1. SQL Client connects to SQL Gateway REST API (localhost:8083) ✅
2. SQL Gateway receives the query ✅
3. SQL Gateway tries to submit job to Job Manager using `rest.address` from config ❌
4. If `rest.address=0.0.0.0`, it fails with connection refused ❌

## Current Status

- ✅ **REST API works**: `./use-flink-rest-api.sh "SELECT 'hello world';"` works
- ✅ **Gateway mode connects**: The SQL Client connects to the SQL Gateway
- ❌ **Interactive queries fail**: When executing queries, connection refused occurs

## Workaround: Use REST API for Now

Since REST API works reliably, use it instead of interactive mode:

### Option 1: Use REST API Script

```bash
# Single query
./use-flink-rest-api.sh "SELECT 'hello world';"

# Create table
./use-flink-rest-api.sh "CREATE TABLE user_actions (...);"

# Query table
./use-flink-rest-api.sh "SELECT * FROM user_actions LIMIT 10;"
```

### Option 2: Use REST API Directly

```bash
# Create session
SESSION_ID=$(curl -s -X POST http://localhost:8083/v1/sessions \
  -H "Content-Type: application/json" \
  -d '{"sessionName": "my-session"}' | \
  python3 -c "import sys, json; print(json.load(sys.stdin)['sessionHandle'])")

# Execute queries
curl -X POST "http://localhost:8083/v1/sessions/$SESSION_ID/statements" \
  -H "Content-Type: application/json" \
  -d '{"statement": "SELECT '\''hello world'\''"}'

# Get results
OPERATION_ID="<from previous response>"
curl -s "http://localhost:8083/v1/sessions/$SESSION_ID/operations/$OPERATION_ID/result/0" | python3 -m json.tool
```

### Option 3: Python Client

Create a simple Python wrapper for interactive-like experience:

```python
#!/usr/bin/env python3
import requests
import json
import sys

GATEWAY_URL = "http://localhost:8083"

# Create session
session_response = requests.post(
    f"{GATEWAY_URL}/v1/sessions",
    json={"sessionName": f"interactive-{id()}"}
)
session_id = session_response.json()["sessionHandle"]
print(f"Session: {session_id}")

# Interactive loop
while True:
    query = input("Flink SQL> ")
    if query.lower() in ["quit", "exit", "q"]:
        break
    
    # Execute
    response = requests.post(
        f"{GATEWAY_URL}/v1/sessions/{session_id}/statements",
        json={"statement": query}
    )
    result = response.json()
    print(json.dumps(result, indent=2))
```

## Why This Happens

Flink 2.1.1's SQL Gateway uses a default configuration where:
- `rest.address` defaults to `0.0.0.0` (bind address, not connect address)
- Config file takes precedence over JVM properties in some cases
- The SQL Gateway needs to connect TO the Job Manager, but uses the bind address instead

## Future Fixes

1. **Use Flink 1.17.2** (may have different config behavior)
2. **Custom Flink image** with proper config baked in
3. **Kubernetes deployment** with proper service discovery
4. **Wait for Flink update** that fixes this config precedence issue

## Summary

- **Interactive mode**: Currently broken due to config override
- **REST API**: Works reliably - use this for now
- **Workaround**: Use `./use-flink-rest-api.sh` or REST API directly
- **Future**: Wait for Flink fix or use custom configuration

