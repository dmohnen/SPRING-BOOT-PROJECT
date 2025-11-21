-- Flink SQL queries for user-actions Kafka topic
-- Use with: podman exec -i sql-gateway /opt/flink/bin/sql-client.sh embedded < flink-kafka-queries.sql

-- ============================================
-- Step 1: Create Kafka table
-- ============================================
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

-- ============================================
-- Step 2: Verify table was created
-- ============================================
SHOW TABLES;

-- ============================================
-- Step 3: Query Examples
-- ============================================

-- View all messages (limit to first 10)
SELECT * FROM user_actions LIMIT 10;

-- Count total messages
SELECT COUNT(*) as total_messages FROM user_actions;

-- Count messages per user
SELECT 
    `user`, 
    COUNT(*) as message_count
FROM user_actions
GROUP BY `user`
ORDER BY message_count DESC;

-- Find users with most actions (by array size)
SELECT 
    `user`,
    actions,
    `timestamp`,
    CARDINALITY(actions) as action_count
FROM user_actions
ORDER BY action_count DESC
LIMIT 10;

-- Filter by specific users
SELECT * FROM user_actions
WHERE `user` IN ('alice', 'bob', 'charlie');

-- Recent messages (last 20)
SELECT 
    `user`,
    actions,
    FROM_UNIXTIME(`timestamp` / 1000) as event_time,
    `timestamp`
FROM user_actions
ORDER BY `timestamp` DESC
LIMIT 20;

-- Unnest actions array to see individual actions
SELECT 
    `user`,
    action,
    FROM_UNIXTIME(`timestamp` / 1000) as event_time
FROM user_actions,
    UNNEST(actions) AS t(action)
ORDER BY `timestamp` DESC
LIMIT 50;

-- Count actions by type (most common actions)
SELECT 
    action,
    COUNT(*) as count
FROM (
    SELECT `user`, UNNEST(actions) as action, `timestamp`
    FROM user_actions
)
GROUP BY action
ORDER BY count DESC;

-- Time-based windowed aggregation (messages per minute per user)
SELECT 
    `user`,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    COUNT(*) as message_count
FROM user_actions
GROUP BY `user`, TUMBLE(rowtime, INTERVAL '1' MINUTE)
ORDER BY window_start DESC, message_count DESC;

-- Find users who performed specific actions
SELECT DISTINCT `user`
FROM user_actions
WHERE array_contains(actions, 'login');

-- Messages in the last hour
SELECT 
    `user`,
    actions,
    FROM_UNIXTIME(`timestamp` / 1000) as event_time
FROM user_actions
WHERE `timestamp` > UNIX_TIMESTAMP() * 1000 - 3600000
ORDER BY `timestamp` DESC;

-- Average number of actions per message per user
SELECT 
    `user`,
    COUNT(*) as message_count,
    AVG(CAST(CARDINALITY(actions) AS DOUBLE)) as avg_actions_per_message
FROM user_actions
GROUP BY `user`
ORDER BY avg_actions_per_message DESC;

