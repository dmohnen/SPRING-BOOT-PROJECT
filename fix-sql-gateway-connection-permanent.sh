#!/bin/bash
# Permanently fix SQL Gateway connection by updating both config.yaml and flink-conf.yaml

set -e

echo "=== Fixing SQL Gateway Connection (Permanent Fix) ==="
echo ""

# Get current Job Manager IP
JM_IP=$(podman inspect flink-jobmanager 2>/dev/null | python3 -c \
  "import sys, json; d=json.load(sys.stdin)[0]; nets=d.get('NetworkSettings', {}).get('Networks', {}); flink_net=[k for k in nets.keys() if 'flink' in k.lower()]; print(nets[flink_net[0]].get('IPAddress', 'flink-jobmanager') if flink_net and nets[flink_net[0]].get('IPAddress') else 'flink-jobmanager')" 2>/dev/null)

echo "Job Manager IP: $JM_IP"
echo "Using IP address for rest.address (more reliable)"
echo "Using hostname 'flink-jobmanager' for RPC (more stable)"
echo ""

# Update config.yaml if it exists (Flink 2.x)
if podman exec sql-gateway test -f /opt/flink/conf/config.yaml 2>/dev/null; then
    echo "1. Updating config.yaml..."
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
    echo "   ✓ Updated config.yaml"
else
    echo "1. config.yaml not found (using flink-conf.yaml only)"
fi

# Update flink-conf.yaml
echo ""
echo "2. Updating flink-conf.yaml..."
podman exec sql-gateway bash -c "
  # Remove old entries
  sed -i '/^rest\.address:/d' /opt/flink/conf/flink-conf.yaml 2>/dev/null || true
  sed -i '/^jobmanager\.rpc\.address:/d' /opt/flink/conf/flink-conf.yaml 2>/dev/null || true
  
  # Add new entries
  echo 'rest.address: $JM_IP' >> /opt/flink/conf/flink-conf.yaml
  echo 'jobmanager.rpc.address: flink-jobmanager' >> /opt/flink/conf/flink-conf.yaml
"
echo "   ✓ Updated flink-conf.yaml"

# Verify
echo ""
echo "3. Verifying configuration..."
echo "   config.yaml:"
podman exec sql-gateway grep -E "address|port" /opt/flink/conf/config.yaml | sed 's/^/     /'
echo ""
echo "   flink-conf.yaml (relevant lines):"
podman exec sql-gateway grep -E "rest\.address|jobmanager\.rpc\.address" /opt/flink/conf/flink-conf.yaml | grep -v "^#" | sed 's/^/     /'

# Restart
echo ""
echo "4. Restarting SQL Gateway..."
podman restart sql-gateway
echo "   Waiting for startup (15 seconds)..."
sleep 15

# Test
echo ""
echo "5. Testing connection..."
if curl -s http://localhost:8083/info > /dev/null 2>&1; then
    echo "   ✓ SQL Gateway is accessible"
    
    SESSION=$(curl -s -X POST http://localhost:8083/v1/sessions -H "Content-Type: application/json" -d '{}' | \
      python3 -c "import sys, json; print(json.load(sys.stdin).get('sessionHandle', 'failed'))" 2>/dev/null)
    
    if [ "$SESSION" != "failed" ] && [ -n "$SESSION" ]; then
        echo "   ✓ Session created successfully"
        curl -s -X DELETE "http://localhost:8083/v1/sessions/$SESSION" > /dev/null
        echo ""
        echo "=== Fix Complete ==="
        echo ""
        echo "✓ SQL Gateway is now connected to Job Manager"
        echo "✓ Both config.yaml and flink-conf.yaml are updated"
        echo "✓ Using hostname 'flink-jobmanager' for stability"
    else
        echo "   ⚠ Session creation may have issues"
    fi
else
    echo "   ⚠ SQL Gateway may not be ready yet"
fi

echo ""
echo "Note: If you recreate the SQL Gateway container, you'll need to run this script again"
echo "      or update the container startup command to use the correct config."

