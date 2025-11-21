-- Minimal CREATE TABLE - try this first if getting JobSubmissionException
-- This version has minimal options to avoid serialization issues
-- NOTE: group.id is REQUIRED for Kafka consumer

CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = 'kafka:9092',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json'
);

