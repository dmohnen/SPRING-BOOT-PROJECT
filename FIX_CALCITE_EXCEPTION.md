# Fix: CalciteException - Non-query expression encountered in illegal context

## The Error

```
org.apache.calcite.runtime.CalciteException: Non-query expression encountered in illegal context
```

When running: `SELECT * FROM user_actions;`

## Root Cause

In Flink SQL, when querying a **source-only table** (like a Kafka topic), you can't just run a plain `SELECT` statement in some contexts. The query needs to be:

1. Part of a **CREATE VIEW AS** statement, or
2. Part of an **INSERT INTO** statement, or
3. Run with proper **runtime mode** configuration

Flink treats Kafka source tables as streaming sources that need to be consumed continuously, not as batch tables.

## Solutions

### Solution 1: Create a View First (Recommended)

Instead of querying directly, create a view:

```sql
-- Create view
CREATE VIEW user_actions_view AS
SELECT * FROM user_actions;

-- Then query the view
SELECT * FROM user_actions_view LIMIT 10;
```

### Solution 2: Set Runtime Mode to Streaming

Before querying, set the execution mode:

```sql
-- Set runtime mode
SET 'execution.runtime-mode' = 'streaming';

-- Now query directly
SELECT * FROM user_actions;
```

### Solution 3: Use INSERT INTO (For Continuous Queries)

If you want to process the stream:

```sql
-- Create a sink table (e.g., print to console)
CREATE TABLE print_sink (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'print'
);

-- Insert from source to sink
INSERT INTO print_sink
SELECT * FROM user_actions;
```

### Solution 4: Use LIMIT or Sample

Sometimes adding LIMIT helps:

```sql
-- Try with LIMIT
SELECT * FROM user_actions LIMIT 100;
```

Or use TEMPORARY TABLE:

```sql
-- Create temporary view
CREATE TEMPORARY VIEW temp_actions AS
SELECT * FROM user_actions;

-- Query temporary view
SELECT * FROM temp_actions LIMIT 10;
```

## Complete Working Example

Here's a complete example that works:

```sql
-- 1. Set runtime mode
SET 'execution.runtime-mode' = 'streaming';

-- 2. Create the source table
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

-- 3. Create a view
CREATE VIEW user_actions_view AS
SELECT * FROM user_actions;

-- 4. Query the view with LIMIT
SELECT * FROM user_actions_view LIMIT 10;
```

Or query directly after setting runtime mode:

```sql
SET 'execution.runtime-mode' = 'streaming';
SELECT `user`, actions, `timestamp` FROM user_actions LIMIT 10;
```

## Using REST API

When using REST API, wrap the query properly:

```bash
# Use CREATE VIEW
./use-flink-rest-api.sh "CREATE VIEW user_actions_view AS SELECT * FROM user_actions;"

# Then query
./use-flink-rest-api.sh "SELECT * FROM user_actions_view LIMIT 10;"
```

## Why This Happens

Flink SQL distinguishes between:
- **Source tables**: Read-only (e.g., Kafka topics)
- **Sink tables**: Write-only (e.g., Kafka topics, databases)
- **Temporary tables**: Session-scoped

When querying a source table directly without proper context, Flink's SQL parser may not know how to handle it, especially in interactive mode where there's no explicit streaming context.

## Summary

- **Error**: CalciteException - Non-query expression encountered
- **Cause**: Querying Kafka source table without proper streaming context
- **Solution 1**: Create a VIEW first, then query it
- **Solution 2**: Set `execution.runtime-mode` = 'streaming'
- **Solution 3**: Use INSERT INTO to a sink table
- **Best Practice**: Always set runtime mode or use VIEWs for source tables

Try Solution 1 (CREATE VIEW) first - it's the most reliable!

