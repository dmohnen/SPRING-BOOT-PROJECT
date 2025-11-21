# Podman Container Networking and Bridging

## Yes, Podman Containers Can Be Bridged!

Podman containers can be connected to multiple networks simultaneously, allowing them to communicate with containers on different networks.

## What We Just Did

We connected Flink containers to Kafka's network so they can communicate:

```bash
# Connect containers to an existing network
podman network connect kafka_default sql-gateway
podman network connect kafka_default flink-jobmanager
podman network connect kafka_default flink-taskmanager-1
podman network connect kafka_default flink-taskmanager-2
podman network connect kafka_default flink-taskmanager-3
```

## Network Management Commands

### List Networks
```bash
podman network ls
```

### Inspect a Network
```bash
podman network inspect kafka_default
podman network inspect flink-network
```

### Connect Container to Network
```bash
podman network connect <network-name> <container-name>
```

### Disconnect Container from Network
```bash
podman network disconnect <network-name> <container-name>
```

### Create a New Network
```bash
podman network create my-network
```

### Remove a Network
```bash
podman network rm <network-name>
```

## Verify Container Networks

### Check which networks a container is on:
```bash
podman inspect <container-name> | grep -A 10 "Networks"
```

Or using jq (if available):
```bash
podman inspect <container-name> | jq '.[0].NetworkSettings.Networks | keys'
```

### Check container IPs on each network:
```bash
podman inspect <container-name> | jq '.[0].NetworkSettings.Networks'
```

## Network Bridging Strategies

### Strategy 1: Connect Containers to Multiple Networks (What We Did)

**Pros:**
- Containers stay on their original networks
- Can selectively connect containers
- Minimal disruption

**Cons:**
- Containers have multiple IP addresses
- Need to manage connections manually

```bash
# Example: Connect Flink to Kafka's network
podman network connect kafka_default sql-gateway
```

### Strategy 2: Create a Shared Network

**Pros:**
- All containers on one network
- Simpler management
- Better for new setups

**Cons:**
- Need to recreate containers or disconnect/reconnect

```bash
# Create a shared network
podman network create shared-network

# Connect all containers to it
podman network connect shared-network kafka
podman network connect shared-network sql-gateway
podman network connect shared-network flink-jobmanager
# ... etc
```

### Strategy 3: Use Host Network Mode

**Pros:**
- Containers use host's network directly
- No network isolation
- Simplest for local development

**Cons:**
- Less secure
- Port conflicts possible
- No network isolation

```bash
# Run container with host network
podman run --network host <image>
```

### Strategy 4: Use Network Aliases

You can add network aliases so containers can be reached by different names:

```bash
# Connect with alias
podman network connect --alias kafka-broker kafka_default kafka
```

## Current Setup

After our changes, your containers are on:

**Kafka:**
- `kafka_default` network (primary)
- IP: 10.89.1.15

**Flink Containers:**
- `flink-network` (primary)
- `kafka_default` (bridged) - allows communication with Kafka

This means:
- Flink containers can reach Kafka via `kafka:9092`
- Flink containers can still communicate with each other on `flink-network`
- Both networks are active simultaneously

## Verify Connectivity

### Test if containers can reach each other:

```bash
# From SQL Gateway, test Kafka connection
podman exec sql-gateway getent hosts kafka

# Check if Kafka port is accessible (if tools available)
podman exec sql-gateway sh -c "timeout 2 bash -c '</dev/tcp/kafka/9092' && echo 'Connected' || echo 'Failed'"
```

### Check DNS Resolution:

```bash
# From any container, check if it can resolve the other
podman exec sql-gateway nslookup kafka 2>/dev/null || \
podman exec sql-gateway getent hosts kafka
```

## Best Practices

1. **Use descriptive network names**: `kafka-cluster`, `flink-cluster`, etc.
2. **Document network topology**: Keep track of which containers are on which networks
3. **Use network aliases**: Makes containers easier to reference
4. **Create dedicated networks**: Separate networks for different services
5. **Restart after network changes**: Some containers need restart to pick up network changes

## Troubleshooting

### Container can't reach another container:

1. **Check if they're on the same network:**
   ```bash
   podman inspect <container1> | grep -A 5 Networks
   podman inspect <container2> | grep -A 5 Networks
   ```

2. **Verify network connectivity:**
   ```bash
   podman network inspect <network-name>
   ```

3. **Check container is running:**
   ```bash
   podman ps
   ```

4. **Restart containers after network changes:**
   ```bash
   podman restart <container-name>
   ```

### Remove a network connection:

```bash
podman network disconnect kafka_default sql-gateway
```

## Example: Complete Network Setup

```bash
# 1. Create networks
podman network create kafka-net
podman network create flink-net

# 2. Start containers on their networks
podman run -d --network kafka-net --name kafka ...
podman run -d --network flink-net --name sql-gateway ...

# 3. Bridge them together
podman network connect kafka-net sql-gateway

# 4. Verify
podman inspect sql-gateway | grep -A 10 Networks
```

## Summary

✅ **Yes, Podman containers can be bridged!**

- Containers can be on multiple networks simultaneously
- Use `podman network connect` to bridge containers
- Containers can communicate across bridged networks
- This is exactly what we did to connect Flink to Kafka!

