# Flink SQL Windows Guide

Windows allow you to aggregate streaming data over time periods. This guide covers all window types in Flink SQL.

## Window Types

### 1. TUMBLE Window (Tumbling Windows)

**Fixed-size, non-overlapping windows**

```sql
SELECT 
    `user`,
    COUNT(*) as action_count,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    TUMBLE_END(rowtime, INTERVAL '1' MINUTE) as window_end
FROM user_actions_source
GROUP BY 
    `user`,
    TUMBLE(rowtime, INTERVAL '1' MINUTE);
```

**Characteristics:**
- Fixed window size
- No overlap between windows
- Example: 1-minute windows: [00:00-00:01), [00:01-00:02), [00:02-00:03)

**Use cases:**
- Periodic reports
- Fixed-interval aggregations
- Simple time-based grouping

### 2. HOP Window (Sliding Windows)

**Fixed-size, overlapping windows**

```sql
SELECT 
    `user`,
    COUNT(*) as total_actions,
    HOP_START(rowtime, INTERVAL '1' MINUTE, INTERVAL '5' MINUTE) as window_start,
    HOP_END(rowtime, INTERVAL '1' MINUTE, INTERVAL '5' MINUTE) as window_end
FROM user_actions_source
GROUP BY 
    `user`,
    HOP(rowtime, INTERVAL '1' MINUTE, INTERVAL '5' MINUTE);
```

**Parameters:**
- `INTERVAL '1' MINUTE` - Slide interval (how often window moves)
- `INTERVAL '5' MINUTE` - Window size

**Characteristics:**
- Fixed window size
- Overlaps with previous windows
- Example: 5-minute windows sliding every 1 minute

**Use cases:**
- Moving averages
- Trend analysis
- Continuous monitoring

### 3. CUMULATE Window (Cumulative Windows)

**Windows that expand within a maximum size**

```sql
SELECT 
    `user`,
    COUNT(*) as cumulative_actions,
    CUMULATE_START(rowtime, INTERVAL '2' MINUTE, INTERVAL '10' MINUTE) as window_start,
    CUMULATE_END(rowtime, INTERVAL '2' MINUTE, INTERVAL '10' MINUTE) as window_end
FROM user_actions_source
GROUP BY 
    `user`,
    CUMULATE(rowtime, INTERVAL '2' MINUTE, INTERVAL '10' MINUTE);
```

**Parameters:**
- `INTERVAL '2' MINUTE` - Step interval (update frequency)
- `INTERVAL '10' MINUTE` - Maximum window size

**Characteristics:**
- Window grows over time
- Updates at fixed intervals
- Example: Window grows from 2min → 4min → 6min → 8min → 10min, then resets

**Use cases:**
- Progressive aggregations
- Running totals
- Cumulative metrics

### 4. SESSION Window (Session Windows)

**Windows based on inactivity gaps**

```sql
SELECT 
    `user`,
    COUNT(*) as session_actions,
    SESSION_START(rowtime, INTERVAL '30' SECOND) as window_start,
    SESSION_END(rowtime, INTERVAL '30' SECOND) as window_end
FROM user_actions_source
GROUP BY 
    `user`,
    SESSION(rowtime, INTERVAL '30' SECOND);
```

**Parameters:**
- `INTERVAL '30' SECOND` - Gap timeout (inactivity period)

**Characteristics:**
- Window size varies
- Based on event timing, not fixed intervals
- New window starts after gap timeout

**Use cases:**
- User session analysis
- Activity grouping
- Event clustering

## Window Functions

### Window Start/End

All window types support:
- `TUMBLE_START(rowtime, interval)` - Window start time
- `TUMBLE_END(rowtime, interval)` - Window end time
- `HOP_START(rowtime, slide, size)` - Hop window start
- `HOP_END(rowtime, slide, size)` - Hop window end
- `CUMULATE_START(rowtime, step, max)` - Cumulate window start
- `CUMULATE_END(rowtime, step, max)` - Cumulate window end
- `SESSION_START(rowtime, gap)` - Session window start
- `SESSION_END(rowtime, gap)` - Session window end

### Aggregation Functions

Common aggregations in windows:
- `COUNT(*)` - Count events
- `SUM(column)` - Sum values
- `AVG(column)` - Average values
- `MAX(column)` - Maximum value
- `MIN(column)` - Minimum value
- `COUNT(DISTINCT column)` - Count distinct values

## Requirements

### Watermarks

For time-based windows, you need:
1. **Event time column** (rowtime)
2. **Watermark** to handle late events

```sql
CREATE TABLE source (
    ...
    rowtime AS TO_TIMESTAMP_LTZ(`timestamp`, 3),
    WATERMARK FOR rowtime AS rowtime - INTERVAL '5' SECOND
) WITH (...);
```

**Watermark** tells Flink how late events can be:
- `rowtime - INTERVAL '5' SECOND` means events up to 5 seconds late are accepted
- Events later than watermark are dropped

### Time Attributes

Windows require a time attribute:
- **Event time**: `rowtime AS TO_TIMESTAMP_LTZ(timestamp, 3)`
- **Processing time**: `proctime AS PROCTIME()`

Event time is recommended for accurate windowing.

## Examples

### Example 1: Simple Tumbling Window

```sql
-- Count actions per user every minute
SELECT 
    `user`,
    COUNT(*) as actions_per_minute,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as minute
FROM user_actions_source
GROUP BY `user`, TUMBLE(rowtime, INTERVAL '1' MINUTE);
```

### Example 2: Sliding Window Average

```sql
-- Calculate 5-minute moving average, updated every minute
SELECT 
    `user`,
    AVG(CARDINALITY(actions)) as avg_actions,
    HOP_START(rowtime, INTERVAL '1' MINUTE, INTERVAL '5' MINUTE) as window_start
FROM user_actions_source
GROUP BY `user`, HOP(rowtime, INTERVAL '1' MINUTE, INTERVAL '5' MINUTE);
```

### Example 3: Session Analysis

```sql
-- Group events into user sessions (30-second gap)
SELECT 
    `user`,
    COUNT(*) as session_events,
    SESSION_START(rowtime, INTERVAL '30' SECOND) as session_start,
    SESSION_END(rowtime, INTERVAL '30' SECOND) as session_end
FROM user_actions_source
GROUP BY `user`, SESSION(rowtime, INTERVAL '30' SECOND);
```

### Example 4: Multiple Aggregations

```sql
-- Multiple metrics in one window
SELECT 
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    COUNT(*) as total_events,
    COUNT(DISTINCT `user`) as unique_users,
    AVG(CARDINALITY(actions)) as avg_actions,
    MAX(CARDINALITY(actions)) as max_actions
FROM user_actions_source
GROUP BY TUMBLE(rowtime, INTERVAL '1' MINUTE);
```

## Writing Window Results to Kafka

```sql
-- Create sink table
CREATE TABLE window_results (
    `user` STRING,
    action_count BIGINT,
    window_start TIMESTAMP(3),
    window_end TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'window-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Write window results
INSERT INTO window_results
SELECT 
    `user`,
    COUNT(*) as action_count,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    TUMBLE_END(rowtime, INTERVAL '1' MINUTE) as window_end
FROM user_actions_source
GROUP BY `user`, TUMBLE(rowtime, INTERVAL '1' MINUTE);
```

## Time Intervals

Flink SQL supports various interval units:

- `INTERVAL '1' SECOND`
- `INTERVAL '30' SECOND`
- `INTERVAL '1' MINUTE`
- `INTERVAL '5' MINUTE`
- `INTERVAL '1' HOUR`
- `INTERVAL '1' DAY`

## Best Practices

1. **Choose appropriate window type:**
   - TUMBLE for fixed reports
   - HOP for moving averages
   - SESSION for activity grouping

2. **Set watermark appropriately:**
   - Too small: Late events dropped
   - Too large: Memory usage increases

3. **Use event time for accuracy:**
   - Processing time is simpler but less accurate
   - Event time handles out-of-order events

4. **Optimize window size:**
   - Smaller windows = more frequent results
   - Larger windows = less frequent but more aggregated

## Troubleshooting

### No window results

- Check watermark is set correctly
- Verify rowtime column is defined
- Ensure events have timestamps
- Check window size isn't too large

### Late events not included

- Increase watermark interval
- Check event timestamps are correct
- Verify time zone settings

### Windows not closing

- Check watermark is advancing
- Verify events are arriving
- Check for time zone issues

## Files

- `flink-sql-windows-simple.sql` - Simple window example
- `flink-sql-windows-examples.sql` - All window types with examples

## Quick Start

```bash
# Run simple window example
./run-query-to-kafka.sh flink-sql-windows-simple.sql

# Check results
podman exec kafka kafka-console-consumer \
  --bootstrap-server localhost:9092 \
  --topic window-results \
  --from-beginning
```

