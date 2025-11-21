#!/bin/bash
# Quick fix script to update SQL Gateway with current Job Manager IP

set -e

echo "=== Fixing SQL Gateway Connection ==="
echo ""

# Get current Job Manager IP
JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; \
   nets=d.get('NetworkSettings', {}).get('Networks', {}); \
   flink_net=[k for k in nets.keys() if 'flink' in k.lower()]; \
   print(nets[flink_net[0]].get('IPAddress', '') if flink_net and nets[flink_net[0]].get('IPAddress') else '')" 2>/dev/null)

if [ -z "$JM_IP" ]; then
    echo "Error: Could not get Job Manager IP"
    echo "Is the Job Manager running?"
    exit 1
fi

echo "Current Job Manager IP: $JM_IP"
echo ""

# Update config.yaml
echo "Updating config.yaml..."
podman exec sql-gateway bash -c "cat > /opt/flink/conf/config.yaml <<EOF
rest:
  address: $JM_IP
  port: 8081
jobmanager:
  rpc:
    address: flink-jobmanager
    port: 6123
EOF
"
echo "✓ Updated config.yaml"

# Update flink-conf.yaml
echo ""
echo "Updating flink-conf.yaml..."
podman exec sql-gateway bash -c \
  "sed -i 's/^rest\.address:.*/rest.address: $JM_IP/' /opt/flink/conf/flink-conf.yaml 2>/dev/null || \
   echo 'rest.address: $JM_IP' >> /opt/flink/conf/flink-conf.yaml"
echo "✓ Updated flink-conf.yaml"

# Restart
echo ""
echo "Restarting SQL Gateway..."
podman restart sql-gateway
echo "Waiting 20 seconds for startup..."
sleep 20

# Test
echo ""
echo "Testing connection..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "✓ SQL Gateway is accessible"
    
    SESSION=$(curl -s -X POST http://localhost:8083/v1/sessions \
      -H "Content-Type: application/json" -d '{}' | \
      python3 -c "import sys, json; print(json.load(sys.stdin).get('sessionHandle', 'failed'))" 2>/dev/null)
    
    if [ "$SESSION" != "failed" ] && [ -n "$SESSION" ]; then
        echo "✓ Session created successfully"
        curl -s -X DELETE "http://localhost:8083/v1/sessions/$SESSION" > /dev/null
        echo ""
        echo "✓✓✓ Connection refused is FIXED!"
    else
        echo "⚠ Session creation may have issues"
    fi
else
    echo "⚠ SQL Gateway may not be ready yet"
fi

echo ""
echo "=== Fix Complete ==="
echo ""
echo "SQL Gateway is now configured to use Job Manager IP: $JM_IP"
echo "If you still get connection refused, the Job Manager IP may have changed again."

