# Fix: NoSuchMethodError - Version Incompatibility

## The Error

```
java.lang.NoSuchMethodError: 'void org.apache.flink.connector.base.source.reader.fetcher.SingleThreadFetcherManager.<init>(...)'
```

## Root Cause

The Flink 1.18 connector (`3.0.2-1.18`) is **not compatible** with Flink 2.1.1. The method signatures in Flink's core classes changed between versions, causing `NoSuchMethodError`.

## Solution: Use Flink 2.0 Connector

For Flink 2.1.1, you need a connector built for Flink 2.x. Try version `4.0.0-2.0` instead of `4.0.1-2.0`:

### Quick Fix

```bash
# Remove incompatible Flink 1.18 connector
podman exec sql-gateway rm -f /opt/flink/lib/flink-sql-connector-kafka-3.0.2-1.18.jar
podman exec flink-jobmanager rm -f /opt/flink/lib/flink-sql-connector-kafka-3.0.2-1.18.jar

# Install Flink 2.0 connector (4.0.0-2.0)
curl -L -o /tmp/flink-sql-connector-kafka-4.0.0-2.0.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/4.0.0-2.0/flink-sql-connector-kafka-4.0.0-2.0.jar

podman cp /tmp/flink-sql-connector-kafka-4.0.0-2.0.jar sql-gateway:/opt/flink/lib/
podman cp /tmp/flink-sql-connector-kafka-4.0.0-2.0.jar flink-jobmanager:/opt/flink/lib/

# Restart
podman restart sql-gateway
podman restart flink-jobmanager
sleep 10
```

## Version Compatibility

| Flink Version | Compatible Connector Version |
|--------------|------------------------------|
| Flink 1.18.x | `3.0.2-1.18` |
| Flink 2.0.x | `4.0.0-2.0` or `4.0.1-2.0` |
| Flink 2.1.x | `4.0.0-2.0` (may work) or `4.0.1-2.0` (has ClassCastException bug) |

## If 4.0.0-2.0 Still Has Issues

If version 4.0.0-2.0 also has the ClassCastException, you may need to:

1. **Downgrade Flink to 2.0.x** (if possible)
2. **Use Flink 1.18.x** (most stable)
3. **Wait for a fix** in a newer connector version
4. **Use DataStream API** instead of SQL (more complex but more control)

## Alternative: Build from Source

If no connector version works, you may need to build the connector from Flink 2.1.1 source:

```bash
git clone https://github.com/apache/flink.git
cd flink
git checkout release-2.1
cd flink-connectors/flink-sql-connector-kafka
mvn clean package -DskipTests
```

## Summary

- **Error**: `NoSuchMethodError` - version incompatibility
- **Cause**: Flink 1.18 connector not compatible with Flink 2.1.1
- **Solution**: Use Flink 2.0 connector (`4.0.0-2.0`)
- **Note**: Version `4.0.1-2.0` has ClassCastException bug, so try `4.0.0-2.0` first

Try version `4.0.0-2.0` - it should be compatible with Flink 2.1.1!

