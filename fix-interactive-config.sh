#!/bin/bash
# Fix config.yaml for interactive mode

JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | \
    python3 -c "import sys, json; \
    print(json.load(sys.stdin)[0]['NetworkSettings']['Networks']['flink-network']['IPAddress'])")

if [ -z "$JM_IP" ]; then
    echo "Error: Could not get Job Manager IP"
    exit 1
fi

echo "Job Manager IP: $JM_IP"
echo "Fixing config.yaml..."

# Create fixed config file
podman exec sql-gateway bash -c "cat > /opt/flink/conf/config.yaml <<'YAMLEOF'
blob:
  server:
    port: '6124'
taskmanager:
  memory:
    process:
      size: 1728m
  bind-host: 0.0.0.0
  numberOfTaskSlots: 1
jobmanager:
  execution:
    failover-strategy: region
  rpc:
    address: flink-jobmanager
    port: 6123
  memory:
    process:
      size: 1600m
  bind-host: 0.0.0.0
rest:
  address: $JM_IP
  port: 8081
query:
  server:
    port: '6125'
parallelism:
  default: 1
YAMLEOF
"

echo "Restarting SQL Gateway..."
podman restart sql-gateway
sleep 10

echo "Testing..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ SQL Gateway is running"
    echo "Try interactive mode: podman exec -it sql-gateway /opt/flink/bin/sql-client.sh gateway -e localhost:8083"
else
    echo "✗ SQL Gateway failed to start"
    echo "Check logs: podman logs sql-gateway"
fi

