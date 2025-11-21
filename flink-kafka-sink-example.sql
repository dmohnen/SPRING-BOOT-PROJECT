-- Flink SQL: Create Kafka Records from Queries
-- This shows how to query data and write results to Kafka

SET 'execution.runtime-mode' = 'streaming';

-- ============================================
-- Example 1: Transform and Write to New Kafka Topic
-- ============================================

-- Step 1: Create source table (read from user-actions topic)
CREATE TABLE user_actions_source (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT,
    proctime AS PROCTIME(),
    rowtime AS TO_TIMESTAMP_LTZ(`timestamp`, 3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-source-consumer',
    'format' = 'json',
    'json.fail-on-missing-field' = 'false',
    'json.ignore-parse-errors' = 'true',
    'scan.startup.mode' = 'latest-offset'
);

-- Step 2: Create sink table (write to processed-actions topic)
CREATE TABLE processed_actions_sink (
    `user` STRING,
    action_count INT,
    first_action STRING,
    last_action STRING,
    event_time TIMESTAMP(3),
    processed_at TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'processed-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sink-producer',
    'format' = 'json',
    'json.ignore-parse-errors' = 'true'
);

-- Step 3: Query and write to Kafka
-- This will continuously process messages and write results to Kafka
INSERT INTO processed_actions_sink
SELECT 
    `user`,
    CARDINALITY(actions) as action_count,
    actions[1] as first_action,
    actions[CARDINALITY(actions)] as last_action,
    rowtime as event_time,
    PROCTIME() as processed_at
FROM user_actions_source;

-- ============================================
-- Example 2: Aggregate and Write Summary to Kafka
-- ============================================

-- Create sink for user summaries
CREATE TABLE user_summary_sink (
    `user` STRING,
    total_actions INT,
    unique_action_types INT,
    last_seen TIMESTAMP(3),
    window_start TIMESTAMP(3),
    window_end TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-summaries',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Aggregate by user in 1-minute windows and write to Kafka
INSERT INTO user_summary_sink
SELECT 
    `user`,
    COUNT(*) as total_actions,
    COUNT(DISTINCT actions[1]) as unique_action_types,
    MAX(rowtime) as last_seen,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    TUMBLE_END(rowtime, INTERVAL '1' MINUTE) as window_end
FROM user_actions_source
GROUP BY 
    `user`,
    TUMBLE(rowtime, INTERVAL '1' MINUTE);

-- ============================================
-- Example 3: Filter and Transform to New Format
-- ============================================

-- Create sink for filtered high-activity users
CREATE TABLE high_activity_users_sink (
    `user` STRING,
    activity_level STRING,
    action_list STRING,
    timestamp_ms BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'high-activity-users',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Filter users with 3+ actions and write to Kafka
INSERT INTO high_activity_users_sink
SELECT 
    `user`,
    CASE 
        WHEN CARDINALITY(actions) >= 5 THEN 'very_high'
        WHEN CARDINALITY(actions) >= 3 THEN 'high'
        ELSE 'medium'
    END as activity_level,
    ARRAY_JOIN(actions, ',') as action_list,
    `timestamp` as timestamp_ms
FROM user_actions_source
WHERE CARDINALITY(actions) >= 3;

-- ============================================
-- Example 4: Simple Pass-Through (Copy Topic)
-- ============================================

-- Create sink that copies source to new topic
CREATE TABLE user_actions_copy_sink (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions-copy',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Simple copy
INSERT INTO user_actions_copy_sink
SELECT `user`, actions, `timestamp`
FROM user_actions_source;

