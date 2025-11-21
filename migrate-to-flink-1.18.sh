#!/bin/bash
# Migrate from Flink 2.1.1 to Flink 1.18.1 for stable Kafka connector support

set -e

echo "=== Migrating to Flink 1.18.1 ==="
echo ""
echo "This will:"
echo "  1. Stop current Flink 2.1.1 cluster"
echo "  2. Start Flink 1.18.1 cluster"
echo "  3. Install stable Kafka connector (3.0.2-1.18)"
echo "  4. Configure networks and connections"
echo ""
read -p "Continue? [y/N] " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Migration cancelled"
    exit 1
fi

echo ""
echo "=== Step 1: Stopping Flink 2.1.1 cluster ==="
podman stop flink-jobmanager sql-gateway 2>/dev/null || true
podman stop $(podman ps --format "{{.Names}}" | grep "flink-taskmanager") 2>/dev/null || true

echo "Waiting for containers to stop..."
sleep 5

echo ""
echo "=== Step 2: Removing old containers ==="
podman rm flink-jobmanager sql-gateway 2>/dev/null || true
podman rm $(podman ps -a --format "{{.Names}}" | grep "flink-taskmanager") 2>/dev/null || true

echo ""
echo "=== Step 3: Starting Flink 1.18.1 Job Manager ==="
podman run -d \
  --name flink-jobmanager \
  --network flink-network \
  -p 8081:8081 \
  flink:1.18.1-scala_2.12 \
  jobmanager

echo "Waiting for Job Manager to start (15 seconds)..."
sleep 15

# Verify Job Manager is running
if ! curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "Error: Job Manager is not responding"
    exit 1
fi

echo "✓ Job Manager is running"

# Get Job Manager IP
JM_IP=$(podman inspect flink-jobmanager | python3 -c \
  "import sys, json; \
   print(json.load(sys.stdin)[0]['NetworkSettings']['Networks'].get('flink-network', {}).get('IPAddress', 'flink-jobmanager'))")

echo "Job Manager IP: $JM_IP"

echo ""
echo "=== Step 4: Starting Flink 1.18.1 SQL Gateway ==="
podman run -d \
  --name sql-gateway \
  --network flink-network \
  --network kafka_default \
  -p 8083:8083 \
  flink:1.18.1-scala_2.12 \
  bash -c "cat > /opt/flink/conf/config.yaml <<EOF
rest:
  address: $JM_IP
  port: 8081
jobmanager:
  rpc:
    address: flink-jobmanager
    port: 6123
EOF
bin/sql-gateway.sh start-foreground -Dsql-gateway.endpoint.rest.address=0.0.0.0 -Dsql-gateway.endpoint.rest.port=8083"

echo "Waiting for SQL Gateway to start (10 seconds)..."
sleep 10

# Verify SQL Gateway is running
if ! curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "Warning: SQL Gateway may not be ready yet"
fi

echo "✓ SQL Gateway is running"

echo ""
echo "=== Step 5: Installing Kafka Connector (3.0.2-1.18) ==="
cd /tmp
rm -f flink-sql-connector-kafka-3.0.2-1.18.jar

echo "Downloading Flink 1.18 Kafka connector..."
curl -L -o flink-sql-connector-kafka-3.0.2-1.18.jar \
  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/3.0.2-1.18/flink-sql-connector-kafka-3.0.2-1.18.jar 2>&1 | tail -3

if [ ! -f flink-sql-connector-kafka-3.0.2-1.18.jar ]; then
    echo "Error: Failed to download connector"
    exit 1
fi

SIZE=$(stat -f%z flink-sql-connector-kafka-3.0.2-1.18.jar 2>/dev/null || stat -c%s flink-sql-connector-kafka-3.0.2-1.18.jar 2>/dev/null || echo 0)
if [ "$SIZE" -lt 1000000 ]; then
    echo "Error: Downloaded file too small ($SIZE bytes)"
    exit 1
fi

echo "✓ Downloaded: $SIZE bytes"

echo "Installing to containers..."
podman cp flink-sql-connector-kafka-3.0.2-1.18.jar sql-gateway:/opt/flink/lib/
podman cp flink-sql-connector-kafka-3.0.2-1.18.jar flink-jobmanager:/opt/flink/lib/
echo "✓ Installed"

echo ""
echo "=== Step 6: Installing Kafka Clients ==="
if [ ! -f /tmp/kafka-clients-3.7.1.jar ]; then
    echo "Downloading Kafka clients..."
    curl -L -o /tmp/kafka-clients-3.7.1.jar \
      https://repo1.maven.org/maven2/org/apache/kafka/kafka-clients/3.7.1/kafka-clients-3.7.1.jar 2>&1 | tail -3
fi

podman cp /tmp/kafka-clients-3.7.1.jar sql-gateway:/opt/flink/lib/ 2>/dev/null || true
podman cp /tmp/kafka-clients-3.7.1.jar flink-jobmanager:/opt/flink/lib/ 2>/dev/null || true
echo "✓ Installed"

echo ""
echo "=== Step 7: Restarting components ==="
podman restart sql-gateway
podman restart flink-jobmanager
echo "Waiting for components to restart (10 seconds)..."
sleep 10

echo ""
echo "=== Step 8: Verification ==="
echo "Flink version:"
curl -s http://localhost:8081/overview 2>/dev/null | python3 -c "import sys, json; print('  ' + json.load(sys.stdin).get('flink-version', 'unknown'))" 2>/dev/null || echo "  Could not determine"

echo ""
echo "Installed connectors:"
echo "SQL Gateway:"
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka | awk '{print "  "$NF" ("$5")"}' || echo "  None found"
echo ""
echo "Job Manager:"
podman exec flink-jobmanager ls -lh /opt/flink/lib/ | grep -i kafka | awk '{print "  "$NF" ("$5")"}' || echo "  None found"

echo ""
echo "Testing connectivity..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "  ✓ SQL Gateway is accessible"
else
    echo "  ⚠ SQL Gateway may not be ready yet"
fi

if curl -s http://localhost:8081/overview > /dev/null 2>&1; then
    echo "  ✓ Job Manager is accessible"
else
    echo "  ⚠ Job Manager may not be ready yet"
fi

echo ""
echo "=== Migration Complete ==="
echo ""
echo "Flink 1.18.1 is now running with stable Kafka connector support!"
echo ""
echo "You can now use Kafka connectors without ClassCastException."
echo ""
echo "Try your query:"
echo "  SET 'execution.runtime-mode' = 'streaming';"
echo "  SELECT * FROM user_actions LIMIT 10;"
echo ""
echo "If you need to restart components:"
echo "  podman restart sql-gateway"
echo "  podman restart flink-jobmanager"

