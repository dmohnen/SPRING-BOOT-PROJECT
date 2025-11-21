-- Simple Flink SQL Window Example
-- This shows a basic tumbling window aggregation

SET 'execution.runtime-mode' = 'streaming';

-- 1. Source: Read from Kafka
CREATE TABLE user_actions_source (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT,
    rowtime AS TO_TIMESTAMP_LTZ(`timestamp`, 3),
    WATERMARK FOR rowtime AS rowtime - INTERVAL '5' SECOND
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-window-example',
    'format' = 'json',
    'scan.startup.mode' = 'latest-offset'
);

-- 2. Sink: Write window results to Kafka
CREATE TABLE window_results_sink (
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

-- 3. Window Query: Aggregate in 1-minute tumbling windows
INSERT INTO window_results_sink
SELECT 
    `user`,
    COUNT(*) as action_count,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    TUMBLE_END(rowtime, INTERVAL '1' MINUTE) as window_end
FROM user_actions_source
GROUP BY 
    `user`,
    TUMBLE(rowtime, INTERVAL '1' MINUTE);

-- This query:
-- - Groups events by user
-- - Creates 1-minute non-overlapping windows
-- - Counts actions per user per window
-- - Writes results to 'window-results' topic

