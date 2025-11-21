#!/bin/bash
# Test Kafka connectivity from Flink Job Manager

set -e

echo "=== Testing Kafka from Flink Job Manager ==="
echo ""

# Check Job Manager
JOB_MANAGER=$(podman ps --format "{{.Names}}" | grep "flink-jobmanager" | head -1)

if [ -z "$JOB_MANAGER" ]; then
    echo "Error: Flink Job Manager not found"
    exit 1
fi

echo "Job Manager: $JOB_MANAGER"
echo ""

# Test 1: Network connectivity
echo "1. Testing network connectivity..."
if podman exec $JOB_MANAGER bash -c "timeout 5 bash -c 'cat < /dev/null > /dev/tcp/kafka/9092' 2>&1" > /dev/null 2>&1; then
    echo "   ✓ Can connect to kafka:9092"
else
    echo "   ✗ Cannot connect to kafka:9092"
    echo "   → Job Manager may not be on kafka_default network"
fi
echo ""

# Test 2: DNS resolution
echo "2. Testing DNS resolution..."
KAFKA_IP=$(podman exec $JOB_MANAGER getent hosts kafka 2>&1 | awk '{print $1}' | head -1)
if [ -n "$KAFKA_IP" ] && [ "$KAFKA_IP" != "getent:" ]; then
    echo "   ✓ Can resolve 'kafka' to: $KAFKA_IP"
else
    echo "   ✗ Cannot resolve 'kafka' hostname"
fi
echo ""

# Test 3: Network membership
echo "3. Checking network membership..."
NETWORKS=$(podman inspect $JOB_MANAGER | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   print(', '.join(nets.keys()))" 2>/dev/null)

echo "   Job Manager networks: $NETWORKS"

if echo "$NETWORKS" | grep -q "kafka"; then
    echo "   ✓ Job Manager is on kafka network"
else
    echo "   ✗ Job Manager is NOT on kafka network"
    echo "   → Connect it: podman network connect kafka_default $JOB_MANAGER"
fi
echo ""

# Test 4: Get Kafka IP
echo "4. Getting Kafka IP address..."
KAFKA_IP=$(podman inspect kafka | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   kafka_net=[k for k in nets.keys() if 'kafka' in k.lower()]; \
   print(nets[kafka_net[0]].get('IPAddress', '') if kafka_net and nets[kafka_net[0]].get('IPAddress') else '')" 2>/dev/null)

if [ -n "$KAFKA_IP" ]; then
    echo "   Kafka IP: $KAFKA_IP"
    
    # Test direct IP connection
    if podman exec $JOB_MANAGER bash -c "timeout 5 bash -c 'cat < /dev/null > /dev/tcp/$KAFKA_IP/9092' 2>&1" > /dev/null 2>&1; then
        echo "   ✓ Can connect to Kafka via IP: $KAFKA_IP:9092"
    else
        echo "   ✗ Cannot connect to Kafka via IP"
    fi
else
    echo "   ⚠ Could not determine Kafka IP"
fi
echo ""

# Test 5: Test with Java (simulating Flink's connection)
echo "5. Testing with Java (simulating Flink connection)..."
JAVA_TEST=$(podman exec $JOB_MANAGER bash -c "
  java -cp /opt/flink/lib/*:/opt/flink/lib/flink-dist-*.jar \
    -Dlog4j.configuration=file:/opt/flink/conf/log4j.properties \
    org.apache.kafka.clients.admin.AdminClient 2>&1 || echo 'AdminClient not directly callable'
" 2>&1 | head -3)

if echo "$JAVA_TEST" | grep -q "AdminClient"; then
  echo "   Java Kafka classes available"
else
  echo "   ⚠ Cannot directly test with Java (this is normal)"
fi
echo ""

# Test 6: Check Kafka connector JARs
echo "6. Checking Kafka connector JARs in Job Manager..."
KAFKA_JARS=$(podman exec $JOB_MANAGER ls /opt/flink/lib/ 2>/dev/null | grep -i kafka | wc -l | xargs)
if [ "$KAFKA_JARS" -gt 0 ]; then
    echo "   ✓ Found $KAFKA_JARS Kafka-related JAR(s)"
    podman exec $JOB_MANAGER ls /opt/flink/lib/ 2>/dev/null | grep -i kafka | sed 's/^/     /'
else
    echo "   ✗ No Kafka connector JARs found"
    echo "   → Install: ./install-kafka-connector-all-components.sh"
fi
echo ""

# Summary
echo "=== Summary ==="
echo ""

CONNECTIVITY_OK=false
NETWORK_OK=false
JARS_OK=false

if podman exec $JOB_MANAGER bash -c "timeout 3 bash -c 'cat < /dev/null > /dev/tcp/kafka/9092' 2>&1" > /dev/null 2>&1; then
    CONNECTIVITY_OK=true
fi

if echo "$NETWORKS" | grep -q "kafka"; then
    NETWORK_OK=true
fi

if [ "$KAFKA_JARS" -gt 0 ]; then
    JARS_OK=true
fi

if [ "$CONNECTIVITY_OK" = true ] && [ "$NETWORK_OK" = true ] && [ "$JARS_OK" = true ]; then
    echo "✓✓✓ All tests passed! Job Manager can connect to Kafka."
    echo ""
    echo "You can use 'kafka:9092' in your CREATE TABLE statements."
elif [ "$CONNECTIVITY_OK" = true ] && [ "$NETWORK_OK" = true ]; then
    echo "⚠ Connectivity OK, but Kafka connector JARs may be missing."
    echo "   Install: ./install-kafka-connector-all-components.sh"
elif [ "$NETWORK_OK" = false ]; then
    echo "✗ Job Manager is not on kafka network."
    echo "   Fix: podman network connect kafka_default $JOB_MANAGER"
    echo "   Then restart Job Manager: podman restart $JOB_MANAGER"
else
    echo "✗ Some issues detected. Check the tests above."
fi

echo ""
echo "=== Test Complete ==="

