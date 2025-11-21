#!/bin/bash
# Fix ClassCastException by removing conflicting base connector

set -e

echo "=== Fixing ClassCastException ==="
echo ""
echo "The issue: Base connector and SQL connector have API mismatch"
echo "Solution: Remove base connector (SQL connector should be self-contained)"
echo ""

echo "1. Removing base connector from SQL Gateway..."
podman exec sql-gateway rm -f /opt/flink/lib/flink-connector-kafka-4.0.1-2.0.jar && echo "   ✓ Removed" || echo "   ⚠ Not found or already removed"

echo ""
echo "2. Removing base connector from Job Manager..."
podman exec flink-jobmanager rm -f /opt/flink/lib/flink-connector-kafka-4.0.1-2.0.jar && echo "   ✓ Removed" || echo "   ⚠ Not found or already removed"

echo ""
echo "3. Verifying remaining JARs..."
echo "SQL Gateway:"
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka || echo "   No Kafka JARs found"
echo ""
echo "Job Manager:"
podman exec flink-jobmanager ls -lh /opt/flink/lib/ | grep -i kafka || echo "   No Kafka JARs found"

echo ""
echo "4. Restarting components..."
podman restart sql-gateway
podman restart flink-jobmanager
echo "   Waiting for components to start (10 seconds)..."
sleep 10

if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "   ✓ SQL Gateway is accessible"
else
    echo "   ⚠ SQL Gateway may not be ready yet"
fi

if curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "   ✓ Job Manager is accessible"
else
    echo "   ⚠ Job Manager may not be ready yet"
fi

echo ""
echo "=== Summary ==="
echo ""
echo "Removed: flink-connector-kafka-4.0.1-2.0.jar (base connector)"
echo "Kept: flink-sql-connector-kafka-4.0.1-2.0.jar (SQL connector - should be self-contained)"
echo "Kept: kafka-clients-3.7.1.jar (Kafka client library)"
echo ""
echo "The SQL connector should include all necessary classes internally."
echo "Try your query again - the ClassCastException should be resolved!"
echo ""
echo "If you still get errors, check:"
echo "  podman logs sql-gateway --tail 50 | grep -i 'classcast\|error'"

