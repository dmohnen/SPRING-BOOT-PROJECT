-- Simple Example: Query and Write to Kafka
-- This is a minimal example to get started

SET 'execution.runtime-mode' = 'streaming';

-- 1. Source: Read from user-actions topic
CREATE TABLE user_actions_source (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT,
    rowtime AS TO_TIMESTAMP_LTZ(`timestamp`, 3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-query-source',
    'format' = 'json',
    'scan.startup.mode' = 'latest-offset'
);

-- 2. Sink: Write to query-results topic
CREATE TABLE query_results_sink (
    `user` STRING,
    action_count INT,
    processed_time TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'query-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- 3. Query: Transform and write to Kafka
INSERT INTO query_results_sink
SELECT 
    `user`,
    CARDINALITY(actions) as action_count,
    CURRENT_TIMESTAMP as processed_time
FROM user_actions_source;

-- This query will:
-- - Read messages from 'user-actions' topic
-- - Count actions per user
-- - Write results to 'query-results' topic
-- - Run continuously (streaming)

