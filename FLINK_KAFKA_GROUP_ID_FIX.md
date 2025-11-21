# Fix: "Property group.id is required" Error

## Error Message

```
java.lang.IllegalStateException: Property group.id is required when using committed offset for offsets initializer
```

## Cause

When using Flink's Kafka connector with startup modes like `earliest-offset` or `latest-offset`, Flink requires a consumer `group.id` to be specified. This is because Flink needs to track consumer group offsets in Kafka.

## Solution

**Always include `properties.group.id` in your CREATE TABLE statement:**

```sql
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',  -- REQUIRED!
    'format' = 'json'
);
```

## Why It's Required

- Flink uses Kafka's consumer group mechanism to track offsets
- Even if you don't specify `scan.startup.mode`, Flink defaults to using committed offsets
- The `group.id` identifies the consumer group in Kafka
- Multiple Flink jobs can use different group IDs to maintain separate offset tracking

## Complete Working Example

```sql
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT,
    proctime AS PROCTIME(),
    rowtime AS TO_TIMESTAMP_LTZ(`timestamp`, 3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json',
    'json.fail-on-missing-field' = 'false',
    'json.ignore-parse-errors' = 'true',
    'scan.startup.mode' = 'earliest-offset'
);
```

## Notes

- **Group ID naming**: Use descriptive names like `flink-sql-consumer`, `flink-job-1`, etc.
- **Multiple consumers**: Each Flink job/query should use a unique group ID if you want separate offset tracking
- **Offset management**: The group ID determines where Flink stores consumer offsets in Kafka
- **Without startup mode**: Even if you omit `scan.startup.mode`, `group.id` is still required

## Quick Fix

If you're getting this error, simply add this line to your WITH clause:

```sql
'properties.group.id' = 'flink-sql-consumer',
```

Place it after `properties.bootstrap.servers` and before `format`.

