-- Simplified CREATE TABLE statement for testing
-- Use this if the main SQL file has parsing issues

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
    'properties.request.timeout.ms' = '60000',
    'properties.metadata.max.age.ms' = '300000',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json',
    'json.fail-on-missing-field' = 'false',
    'json.ignore-parse-errors' = 'true',
    'scan.startup.mode' = 'earliest-offset'
);

