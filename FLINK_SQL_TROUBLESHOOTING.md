# Flink SQL Troubleshooting

## Error: ParseException at column 460

If you're getting a parse error around column 460 when creating the Kafka table, try these solutions:

### Solution 1: Remove the semicolon (if using REST API)

When sending SQL via REST API, sometimes the semicolon at the end can cause issues. Try without it:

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
)
```

### Solution 2: Use different startup mode

Try using a different startup mode that doesn't have a hyphen:

```sql
'scan.startup.mode' = 'latest-offset'
-- or
'scan.startup.mode' = 'group-offsets'
```

### Solution 3: Escape the hyphen

If using REST API, you might need to escape the hyphen:

```sql
'scan.startup.mode' = 'earliest\\-offset'
```

### Solution 4: Use double quotes for the value

Try using double quotes instead of single quotes:

```sql
'scan.startup.mode' = "earliest-offset"
```

### Solution 5: Simplify the WITH clause

Try creating the table with minimal options first:

```sql
CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);
```

Then add options one by one to identify which one causes the issue.

### Solution 6: Check if you're using the SQL Client correctly

If using the SQL client directly:

```bash
podman exec -it sql-gateway /opt/flink/bin/sql-client.sh embedded
```

Then paste the CREATE TABLE statement line by line, or use:

```bash
podman exec -i sql-gateway /opt/flink/bin/sql-client.sh embedded < flink-kafka-table-create.sql
```

### Solution 7: Check Flink version compatibility

Make sure your Flink version supports the options you're using. For Flink 1.17.2, the syntax should be:

```sql
'scan.startup.mode' = 'earliest-offset'  -- Correct for Flink 1.17+
```

For older versions, you might need:

```sql
'scan.startup.mode' = 'earliest'  -- Older syntax
```

## Common Issues

1. **Reserved keywords**: Always quote `user` and `timestamp` with backticks
2. **String escaping**: When using REST API, escape quotes properly
3. **Hyphens in values**: May need special handling in some contexts
4. **Semicolons**: Sometimes not needed or cause issues in REST API

## Testing the Table Creation

Test with a simple query first:

```sql
-- After creating the table
SHOW TABLES;

-- Then try a simple select
SELECT * FROM user_actions LIMIT 1;
```

