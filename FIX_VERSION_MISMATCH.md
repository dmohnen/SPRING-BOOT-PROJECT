# Fix: Version Mismatch Between SQL Gateway and Job Manager

## The Problem

After fixing the `0.0.0.0:8081` connection issue, you're now getting:
```
java.io.InvalidClassException: org.apache.flink.table.runtime.typeutils.InternalTypeInfo; 
local class incompatible: stream classdesc serialVersionUID = -4229340760390051770, 
local class serialVersionUID = 5235578560101400674
```

## Root Cause

**Version Mismatch**: 
- SQL Gateway: Flink 1.17.2
- Job Manager: Flink 2.1.1

These are incompatible versions. The serialization format changed between versions, causing class incompatibility errors.

## The Solution

You need to use the **same Flink version** for all components:
- SQL Gateway
- Job Manager  
- Task Managers

### Option 1: Use Flink 1.17.2 for Everything (Recommended)

If your Job Manager is Flink 2.1.1, you need to either:

1. **Downgrade Job Manager to 1.17.2**, or
2. **Upgrade SQL Gateway to 2.1.1**

### Option 2: Use Flink 2.1.1 for Everything

Start SQL Gateway with Flink 2.1.1:

```bash
podman stop sql-gateway
podman rm sql-gateway

podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:2.1.1 \
  bash -c 'sed -i "s/^rest.address:.*/rest.address: flink-jobmanager/" /opt/flink/conf/flink-conf.yaml && \
           sed -i "s/^jobmanager.rpc.address:.*/jobmanager.rpc.address: flink-jobmanager/" /opt/flink/conf/flink-conf.yaml && \
           bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083'
```

### Option 3: Check Your Current Setup

First, check what versions you have:

```bash
# Check Job Manager version
curl -s http://localhost:8081/overview | python3 -c "import sys, json; print(json.load(sys.stdin).get('flink-version'))"

# Check SQL Gateway version  
curl -s http://localhost:8083/info | python3 -c "import sys, json; print(json.load(sys.stdin).get('version'))"

# Check container images
podman ps | grep -E "sql-gateway|flink-jobmanager" | awk '{print $2}'
```

Then match them.

## Quick Fix Script

```bash
#!/bin/bash
# Get Job Manager version and match SQL Gateway

JM_VERSION=$(curl -s http://localhost:8081/overview 2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin).get('flink-version', '1.17.2'))" 2>/dev/null || echo "1.17.2")

echo "Job Manager version: $JM_VERSION"
echo "Starting SQL Gateway with matching version..."

podman stop sql-gateway
podman rm sql-gateway

podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:$JM_VERSION \
  bash -c 'sed -i "s/^rest.address:.*/rest.address: flink-jobmanager/" /opt/flink/conf/flink-conf.yaml && \
           sed -i "s/^jobmanager.rpc.address:.*/jobmanager.rpc.address: flink-jobmanager/" /opt/flink/conf/flink-conf.yaml && \
           bin/sql-gateway.sh start-foreground \
           -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
           -Dsql-gateway.endpoint.rest.port=8083'
```

## Summary

- **Problem**: Version mismatch (1.17.2 vs 2.1.1)
- **Solution**: Use the same Flink version for all components
- **Check**: Verify versions match before starting

The `0.0.0.0:8081` error is fixed - now you just need matching versions!

