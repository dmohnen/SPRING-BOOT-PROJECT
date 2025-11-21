-- CREATE TABLE using Kafka's current IP address
-- Use this if hostname 'kafka:9092' causes timeout issues
-- Get current IP: podman inspect kafka | grep IPAddress

CREATE TABLE user_actions (
    `user` STRING,
    actions ARRAY<STRING>,
    `timestamp` BIGINT,
    proctime AS PROCTIME(),
    rowtime AS TO_TIMESTAMP_LTZ(`timestamp`, 3)
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-actions',
    'properties.bootstrap.servers' = '10.89.1.99:9092',
    'properties.request.timeout.ms' = '60000',
    'properties.metadata.max.age.ms' = '300000',
    'properties.group.id' = 'flink-sql-consumer',
    'format' = 'json',
    'json.fail-on-missing-field' = 'false',
    'json.ignore-parse-errors' = 'true',
    'scan.startup.mode' = 'earliest-offset'
);

