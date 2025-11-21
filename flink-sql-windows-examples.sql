-- Flink SQL Window Examples
-- Windows allow you to aggregate data over time periods

SET 'execution.runtime-mode' = 'streaming';

-- ============================================
-- Source Table Setup
-- ============================================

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
    'properties.group.id' = 'flink-window-source',
    'format' = 'json',
    'scan.startup.mode' = 'latest-offset'
);

-- ============================================
-- Example 1: TUMBLE Window (Tumbling Windows)
-- ============================================
-- Fixed-size, non-overlapping windows
-- Example: 1-minute windows that don't overlap

CREATE TABLE tumble_window_results (
    `user` STRING,
    action_count BIGINT,
    window_start TIMESTAMP(3),
    window_end TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'tumble-window-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Aggregate actions per user in 1-minute tumbling windows
INSERT INTO tumble_window_results
SELECT 
    `user`,
    COUNT(*) as action_count,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    TUMBLE_END(rowtime, INTERVAL '1' MINUTE) as window_end
FROM user_actions_source
GROUP BY 
    `user`,
    TUMBLE(rowtime, INTERVAL '1' MINUTE);

-- ============================================
-- Example 2: HOP Window (Sliding Windows)
-- ============================================
-- Fixed-size, overlapping windows
-- Example: 5-minute windows that slide every 1 minute

CREATE TABLE hop_window_results (
    `user` STRING,
    total_actions BIGINT,
    avg_actions_per_event DOUBLE,
    window_start TIMESTAMP(3),
    window_end TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'hop-window-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Aggregate in 5-minute windows sliding every 1 minute
INSERT INTO hop_window_results
SELECT 
    `user`,
    COUNT(*) as total_actions,
    AVG(CARDINALITY(actions)) as avg_actions_per_event,
    HOP_START(rowtime, INTERVAL '1' MINUTE, INTERVAL '5' MINUTE) as window_start,
    HOP_END(rowtime, INTERVAL '1' MINUTE, INTERVAL '5' MINUTE) as window_end
FROM user_actions_source
GROUP BY 
    `user`,
    HOP(rowtime, INTERVAL '1' MINUTE, INTERVAL '5' MINUTE);

-- ============================================
-- Example 3: CUMULATE Window (Cumulative Windows)
-- ============================================
-- Windows that expand within a maximum window size
-- Example: 10-minute windows that update every 2 minutes

CREATE TABLE cumulate_window_results (
    `user` STRING,
    cumulative_actions BIGINT,
    unique_users BIGINT,
    window_start TIMESTAMP(3),
    window_end TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'cumulate-window-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Cumulative aggregation in 10-minute windows updating every 2 minutes
INSERT INTO cumulate_window_results
SELECT 
    'all_users' as `user`,
    COUNT(*) as cumulative_actions,
    COUNT(DISTINCT `user`) as unique_users,
    CUMULATE_START(rowtime, INTERVAL '2' MINUTE, INTERVAL '10' MINUTE) as window_start,
    CUMULATE_END(rowtime, INTERVAL '2' MINUTE, INTERVAL '10' MINUTE) as window_end
FROM user_actions_source
GROUP BY 
    CUMULATE(rowtime, INTERVAL '2' MINUTE, INTERVAL '10' MINUTE);

-- ============================================
-- Example 4: SESSION Window (Session Windows)
-- ============================================
-- Windows based on inactivity gaps
-- Example: Sessions with 30-second gap timeout

CREATE TABLE session_window_results (
    `user` STRING,
    session_actions BIGINT,
    session_duration INTERVAL SECOND(3),
    window_start TIMESTAMP(3),
    window_end TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'session-window-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Group events into sessions with 30-second gap
INSERT INTO session_window_results
SELECT 
    `user`,
    COUNT(*) as session_actions,
    SESSION_END(rowtime, INTERVAL '30' SECOND) - SESSION_START(rowtime, INTERVAL '30' SECOND) as session_duration,
    SESSION_START(rowtime, INTERVAL '30' SECOND) as window_start,
    SESSION_END(rowtime, INTERVAL '30' SECOND) as window_end
FROM user_actions_source
GROUP BY 
    `user`,
    SESSION(rowtime, INTERVAL '30' SECOND);

-- ============================================
-- Example 5: Complex Window Aggregations
-- ============================================
-- Multiple aggregations in a single window

CREATE TABLE complex_window_results (
    window_start TIMESTAMP(3),
    window_end TIMESTAMP(3),
    total_events BIGINT,
    unique_users BIGINT,
    avg_actions_per_event DOUBLE,
    max_actions INT,
    min_actions INT
) WITH (
    'connector' = 'kafka',
    'topic' = 'complex-window-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Multiple aggregations in 1-minute windows
INSERT INTO complex_window_results
SELECT 
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start,
    TUMBLE_END(rowtime, INTERVAL '1' MINUTE) as window_end,
    COUNT(*) as total_events,
    COUNT(DISTINCT `user`) as unique_users,
    AVG(CARDINALITY(actions)) as avg_actions_per_event,
    MAX(CARDINALITY(actions)) as max_actions,
    MIN(CARDINALITY(actions)) as min_actions
FROM user_actions_source
GROUP BY 
    TUMBLE(rowtime, INTERVAL '1' MINUTE);

-- ============================================
-- Example 6: Window with Filtering
-- ============================================
-- Windows with WHERE clause

CREATE TABLE filtered_window_results (
    `user` STRING,
    high_activity_count BIGINT,
    window_start TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'filtered-window-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Count only high-activity events (3+ actions) in windows
INSERT INTO filtered_window_results
SELECT 
    `user`,
    COUNT(*) as high_activity_count,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start
FROM user_actions_source
WHERE CARDINALITY(actions) >= 3
GROUP BY 
    `user`,
    TUMBLE(rowtime, INTERVAL '1' MINUTE);

-- ============================================
-- Example 7: Window with Multiple Grouping Keys
-- ============================================
-- Group by multiple fields in windows

CREATE TABLE multi_group_window_results (
    `user` STRING,
    first_action STRING,
    action_count BIGINT,
    window_start TIMESTAMP(3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'multi-group-window-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

-- Group by user and first action in windows
INSERT INTO multi_group_window_results
SELECT 
    `user`,
    actions[1] as first_action,
    COUNT(*) as action_count,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start
FROM user_actions_source
WHERE CARDINALITY(actions) > 0
GROUP BY 
    `user`,
    actions[1],
    TUMBLE(rowtime, INTERVAL '1' MINUTE);

