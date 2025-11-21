#!/bin/bash
# Verify Kafka connector installation and check for KafkaSource class

echo "=== Verifying Kafka Connector Installation ==="
echo ""

echo "1. Checking installed JARs..."
podman exec sql-gateway ls -lh /opt/flink/lib/ | grep -i kafka
echo ""

echo "2. Verifying base connector JAR..."
if podman exec sql-gateway test -f /opt/flink/lib/flink-connector-kafka-4.0.1-2.0.jar; then
    SIZE=$(podman exec sql-gateway stat -c%s /opt/flink/lib/flink-connector-kafka-4.0.1-2.0.jar 2>/dev/null || echo 0)
    echo "✓ Base connector JAR exists: $SIZE bytes"
    
    # Check if it's a valid ZIP/JAR
    FILE_TYPE=$(podman exec sql-gateway file /opt/flink/lib/flink-connector-kafka-4.0.1-2.0.jar 2>/dev/null | grep -o "Java archive\|Zip archive" || echo "Unknown")
    echo "  File type: $FILE_TYPE"
    
    # Try to list contents
    echo ""
    echo "3. Checking for KafkaSource class..."
    KAFKA_SOURCE=$(podman exec sql-gateway bash -c 'cd /opt/flink/lib && unzip -l flink-connector-kafka-4.0.1-2.0.jar 2>/dev/null | grep -i "KafkaSource" | head -1' 2>/dev/null)
    if [ -n "$KAFKA_SOURCE" ]; then
        echo "✓ Found KafkaSource in JAR:"
        echo "  $KAFKA_SOURCE"
    else
        echo "⚠ KafkaSource not found in JAR"
        echo "  The JAR might be incomplete or corrupted"
        echo "  Trying to reinstall..."
        
        # Reinstall
        cd /tmp
        rm -f flink-connector-kafka-4.0.1-2.0.jar
        echo "  Downloading fresh copy..."
        curl -L -o flink-connector-kafka-4.0.1-2.0.jar \
          https://repo1.maven.org/maven2/org/apache/flink/flink-connector-kafka/4.0.1-2.0/flink-connector-kafka-4.0.1-2.0.jar 2>&1 | tail -3
        
        if [ -f flink-connector-kafka-4.0.1-2.0.jar ]; then
            NEW_SIZE=$(stat -f%z flink-connector-kafka-4.0.1-2.0.jar 2>/dev/null || stat -c%s flink-connector-kafka-4.0.1-2.0.jar 2>/dev/null || echo 0)
            echo "  Downloaded: $NEW_SIZE bytes"
            
            # Verify it has KafkaSource
            if unzip -l flink-connector-kafka-4.0.1-2.0.jar 2>/dev/null | grep -qi "KafkaSource"; then
                echo "  ✓ New JAR contains KafkaSource"
                echo "  Installing..."
                podman cp flink-connector-kafka-4.0.1-2.0.jar sql-gateway:/opt/flink/lib/
                podman restart sql-gateway
                sleep 10
                echo "  ✓ Installed and restarted"
            else
                echo "  ✗ New JAR also doesn't contain KafkaSource"
                echo "  This may be a compatibility issue"
            fi
        fi
    fi
else
    echo "✗ Base connector JAR not found!"
    echo "  Install it with: ./install-kafka-connector-complete.sh"
fi

echo ""
echo "4. Checking SQL connector..."
if podman exec sql-gateway test -f /opt/flink/lib/flink-sql-connector-kafka-4.0.1-2.0.jar; then
    echo "✓ SQL connector JAR exists"
else
    echo "✗ SQL connector JAR not found"
fi

echo ""
echo "5. Checking Kafka clients..."
if podman exec sql-gateway test -f /opt/flink/lib/kafka-clients-*.jar; then
    echo "✓ Kafka clients JAR exists"
    podman exec sql-gateway ls -lh /opt/flink/lib/kafka-clients-*.jar
else
    echo "✗ Kafka clients JAR not found"
fi

echo ""
echo "=== Done ==="

