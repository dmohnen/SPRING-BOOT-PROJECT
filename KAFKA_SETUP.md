# Kafka Setup Guide

## Fixing "UnknownHostException: kafka" Error

If you're getting `java.net.UnknownHostException: kafka`, it means Kafka is running in Docker and advertising itself as "kafka:9092", but your application running outside Docker can't resolve that hostname.

### Solution 1: Add hostname to /etc/hosts (Quick Fix)

Add this line to your `/etc/hosts` file:

```bash
sudo echo "127.0.0.1 kafka" >> /etc/hosts
```

Or manually edit `/etc/hosts` and add:
```
127.0.0.1 kafka
```

### Solution 2: Fix Kafka Docker Configuration (Recommended)

If you control the Kafka Docker setup, configure Kafka to advertise `localhost:9092` instead of `kafka:9092`. 

In your `docker-compose.yml` or Kafka configuration, set:
```yaml
KAFKA_ADVERTISED_LISTENERS: PLAINTEXT://localhost:9092
```

Or in Kafka server.properties:
```properties
advertised.listeners=PLAINTEXT://localhost:9092
```

### Solution 3: Run Application in Docker

Run your Spring Boot application in the same Docker network as Kafka, so it can resolve the "kafka" hostname.

### Solution 4: Use Environment Variable

Set the bootstrap servers explicitly:
```bash
export KAFKA_BOOTSTRAP_SERVERS=localhost:9092
mvn spring-boot:run
```

### Verify Kafka is Running

Check if Kafka is accessible:
```bash
# Test connection
telnet localhost 9092

# Or use kafka-console-producer to test
docker exec -it <kafka-container> kafka-console-producer --bootstrap-server localhost:9092 --topic test
```

## Checking Kafka Queue Depth with Podman

### 1. Find Your Kafka Container

First, list your Podman containers to find the Kafka container name:
```bash
podman ps
```

Or if using Podman pods:
```bash
podman pod ps
podman ps --pod
```

### 2. Check Topic Information and Message Counts

**List all topics:**
```bash
podman exec -it <kafka-container-name> kafka-topics --bootstrap-server localhost:9092 --list
```

**Describe a specific topic (shows partition info and message counts):**
```bash
podman exec -it <kafka-container-name> kafka-topics --bootstrap-server localhost:9092 --describe --topic user-actions
```

**Get detailed partition information with offsets:**
```bash
# For Confluent Platform (newer CLI)
podman exec -it <kafka-container-name> kafka-run-class kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions

# Or for older Kafka images with .sh scripts:
podman exec -it <kafka-container-name> kafka-run-class.sh kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions
```

### 3. Check Consumer Lag (Queue Depth)

**List consumer groups:**
```bash
podman exec -it <kafka-container-name> kafka-consumer-groups --bootstrap-server localhost:9092 --list
```

**Check consumer lag for a specific consumer group:**
```bash
podman exec -it <kafka-container-name> kafka-consumer-groups --bootstrap-server localhost:9092 --group <consumer-group-name> --describe
```

**Check all consumer groups with lag:**
```bash
podman exec -it <kafka-container-name> kafka-consumer-groups --bootstrap-server localhost:9092 --all-groups --describe
```

### 4. Monitor Topic in Real-Time

**Consume messages to see queue depth:**
```bash
podman exec -it <kafka-container-name> kafka-console-consumer --bootstrap-server localhost:9092 --topic user-actions --from-beginning
```

**Count messages in a topic (approximate):**
```bash
# For Confluent Platform
podman exec -it <kafka-container-name> kafka-run-class kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions --time -1 | awk -F: '{sum += $3} END {print sum}'

# For older Kafka images
podman exec -it <kafka-container-name> kafka-run-class.sh kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions --time -1 | awk -F: '{sum += $3} END {print sum}'
```

### 5. Quick Queue Depth Check Script

Create a simple script to check queue depth:
```bash
# Get the latest offset (end of queue) - try without .sh first (Confluent Platform)
LATEST=$(podman exec <kafka-container-name> kafka-run-class kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions --time -1 2>/dev/null | awk -F: '{sum += $3} END {print sum}') || \
LATEST=$(podman exec <kafka-container-name> kafka-run-class.sh kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions --time -1 2>/dev/null | awk -F: '{sum += $3} END {print sum}')

# Get the earliest offset (start of queue)
EARLIEST=$(podman exec <kafka-container-name> kafka-run-class kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions --time -2 2>/dev/null | awk -F: '{sum += $3} END {print sum}') || \
EARLIEST=$(podman exec <kafka-container-name> kafka-run-class.sh kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions --time -2 2>/dev/null | awk -F: '{sum += $3} END {print sum}')

# Calculate queue depth
QUEUE_DEPTH=$((LATEST - EARLIEST))
echo "Queue depth for user-actions: $QUEUE_DEPTH messages"
```

### 6. Using Modern Kafka CLI (if available)

If your Kafka image has the newer `kafka` command:
```bash
# List topics
podman exec -it <kafka-container-name> kafka topics --bootstrap-server localhost:9092 --list

# Describe topic
podman exec -it <kafka-container-name> kafka topics --bootstrap-server localhost:9092 --describe --topic user-actions

# Consumer groups
podman exec -it <kafka-container-name> kafka consumer-groups --bootstrap-server localhost:9092 --list
```

### Example: Check user-actions Topic Queue Depth

```bash
# Replace 'kafka' with your actual container name
KAFKA_CONTAINER=$(podman ps --format "{{.Names}}" | grep -i kafka | head -1)

# Check topic details
podman exec -it $KAFKA_CONTAINER kafka-topics --bootstrap-server localhost:9092 --describe --topic user-actions

# Get offset information (try without .sh first for Confluent Platform)
podman exec -it $KAFKA_CONTAINER kafka-run-class kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions || \
podman exec -it $KAFKA_CONTAINER kafka-run-class.sh kafka.tools.GetOffsetShell --broker-list localhost:9092 --topic user-actions
```

