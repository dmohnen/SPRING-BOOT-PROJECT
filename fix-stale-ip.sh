#!/bin/bash
# Fix NoRouteToHostException caused by stale IP address in config

set -e

echo "=== Fixing Stale IP Address Issue ==="
echo ""

echo "Using hostname 'flink-jobmanager' instead of IP (more stable across restarts)"
echo ""

# Verify hostname resolution
if podman exec sql-gateway getent hosts flink-jobmanager > /dev/null 2>&1; then
    echo "✓ SQL Gateway can resolve 'flink-jobmanager' hostname"
    REST_ADDRESS="flink-jobmanager"
else
    echo "✗ SQL Gateway cannot resolve 'flink-jobmanager' hostname"
    echo "  Falling back to IP address..."
    JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | python3 -c \
      "import sys, json; \
       print(json.load(sys.stdin)[0]['NetworkSettings']['Networks'].get('flink-network', {}).get('IPAddress', 'flink-jobmanager'))")
    REST_ADDRESS="$JM_IP"
fi

echo ""
echo "Updating SQL Gateway config to use: $REST_ADDRESS"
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
  address: $REST_ADDRESS
  port: 8081
query:
  server:
    port: '6125'
parallelism:
  default: 1
YAMLEOF
"

echo "✓ Config updated"
echo ""

echo "Verifying config..."
podman exec sql-gateway cat /opt/flink/conf/config.yaml 2>/dev/null | grep -E "rest.address|jobmanager.rpc.address"
echo ""

echo "Restarting SQL Gateway..."
podman restart sql-gateway
sleep 10

if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ SQL Gateway restarted"
    echo ""
    echo "Checking for errors..."
    sleep 5
    ERRORS=$(podman logs sql-gateway --tail 30 2>&1 | grep -i "noroutetohost\|10.89.0.76" | tail -3)
    if [ -z "$ERRORS" ]; then
        echo "✓ No recent NoRouteToHostException errors"
    else
        echo "⚠ Still seeing errors:"
        echo "$ERRORS"
    fi
else
    echo "✗ SQL Gateway may not be ready yet"
fi

echo ""
echo "=== Done ==="
echo ""
echo "The config now uses: $REST_ADDRESS"
echo "Try your query again - the NoRouteToHostException should be resolved!"

