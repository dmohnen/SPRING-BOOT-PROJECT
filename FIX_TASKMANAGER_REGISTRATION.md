# Fix: NoResourceAvailableException - Task Manager Registration

## The Problem

You get `NoResourceAvailableException: Could not acquire the minimum required resources` because the Task Manager cannot register with the Job Manager.

## Root Cause

Flink's Pekko RPC system uses the container's hostname internally. If the Job Manager container hostname doesn't match the configured RPC address, Task Managers cannot connect.

## The Solution

**Set the Job Manager container hostname to `flink-jobmanager` when starting it:**

```bash
podman run -d \
  --name flink-jobmanager \
  --hostname flink-jobmanager \
  --network flink-network \
  -p 8081:8081 \
  flink:1.18.1-scala_2.12 \
  jobmanager
```

Then configure both Job Manager and Task Manager to use this hostname:

```bash
# Update Job Manager config
podman exec flink-jobmanager bash -c \
  "sed -i 's/^jobmanager\.rpc\.address:.*/jobmanager.rpc.address: flink-jobmanager/' /opt/flink/conf/flink-conf.yaml"

# Restart Job Manager
podman restart flink-jobmanager

# Start Task Manager with hostname
podman run -d \
  --name flink-taskmanager-1 \
  --network flink-network \
  --network kafka_default \
  -e JOB_MANAGER_RPC_ADDRESS=flink-jobmanager \
  flink:1.18.1-scala_2.12 \
  taskmanager
```

## Why This Works

1. **Container hostname**: Setting `--hostname flink-jobmanager` ensures the container's hostname matches what Flink expects
2. **Pekko RPC**: Flink's internal RPC system uses the container hostname for actor addresses
3. **DNS resolution**: Podman's DNS resolves `flink-jobmanager` to the correct container
4. **Stability**: Using hostname instead of IP prevents issues when containers restart and get new IPs

## Complete Setup Script

```bash
#!/bin/bash
# Complete Flink cluster setup with correct hostnames

# Start Job Manager with hostname
podman run -d \
  --name flink-jobmanager \
  --hostname flink-jobmanager \
  --network flink-network \
  -p 8081:8081 \
  flink:1.18.1-scala_2.12 \
  jobmanager

sleep 15

# Configure Job Manager
podman exec flink-jobmanager bash -c \
  "sed -i 's/^jobmanager\.rpc\.address:.*/jobmanager.rpc.address: flink-jobmanager/' /opt/flink/conf/flink-conf.yaml"

podman restart flink-jobmanager
sleep 15

# Start Task Manager
podman run -d \
  --name flink-taskmanager-1 \
  --network flink-network \
  --network kafka_default \
  -e JOB_MANAGER_RPC_ADDRESS=flink-jobmanager \
  flink:1.18.1-scala_2.12 \
  taskmanager

sleep 20

# Verify
curl -s http://localhost:8081/overview | python3 -c \
  "import sys, json; d=json.load(sys.stdin); \
   print(f'Task Managers: {d.get(\"taskmanagers\", 0)}'); \
   print(f'Slots Available: {d.get(\"slots-available\", 0)}')"
```

## Verification

Check that Task Managers are registered:

```bash
curl -s http://localhost:8081/overview | python3 -c \
  "import sys, json; d=json.load(sys.stdin); \
   print(f'Task Managers: {d.get(\"taskmanagers\", 0)}')"
```

Should show: `Task Managers: 1` (or more)

## Troubleshooting

If Task Manager still doesn't register:

1. **Check hostname resolution:**
   ```bash
   podman exec flink-taskmanager-1 getent hosts flink-jobmanager
   ```

2. **Check RPC connectivity:**
   ```bash
   podman exec flink-taskmanager-1 bash -c \
     "timeout 3 bash -c 'cat < /dev/null > /dev/tcp/flink-jobmanager/6123'"
   ```

3. **Check Job Manager logs:**
   ```bash
   podman logs flink-jobmanager --tail 20 | grep -E "RPC|ResourceManager|ERROR"
   ```

4. **Check Task Manager logs:**
   ```bash
   podman logs flink-taskmanager-1 --tail 20 | grep -E "ResourceManager|ERROR|Connected"
   ```

## Key Points

- **Always use `--hostname flink-jobmanager`** when starting the Job Manager
- **Use hostname `flink-jobmanager`** in RPC configuration (not IP addresses)
- **Task Managers must be on both `flink-network` and `kafka_default`** networks
- **Wait 15-20 seconds** after starting containers for them to register

## Summary

The fix is simple but critical: **set the Job Manager container hostname to `flink-jobmanager`**. This ensures Flink's internal RPC system works correctly and Task Managers can register successfully.

