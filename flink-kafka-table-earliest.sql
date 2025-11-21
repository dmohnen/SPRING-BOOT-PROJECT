-- CREATE TABLE for Kafka with Flink - Reads ALL messages (earliest-offset)
-- Use this if you want to read existing messages in the topic

SET 'execution.runtime-mode' = 'streaming';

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
    'properties.client.dns.lookup' = 'use_all_dns_ips',
    'properties.request.timeout.ms' = '120000',
    'properties.metadata.max.age.ms' = '300000',
    'properties.connections.max.idle.ms' = '540000',
    'properties.reconnect.backoff.ms' = '50',
    'properties.reconnect.backoff.max.ms' = '1000',
    'properties.retry.backoff.ms' = '100',
    'properties.retries' = '2147483647',
    'properties.max.in.flight.requests.per.connection' = '5',
    'properties.enable.idempotence' = 'true',
    'properties.session.timeout.ms' = '30000',
    'properties.heartbeat.interval.ms' = '10000',
    'properties.max.poll.interval.ms' = '300000',
    'properties.connection.max.idle.ms' = '540000',
    'format' = 'json',
    'json.fail-on-missing-field' = 'false',
    'json.ignore-parse-errors' = 'true',
    'scan.startup.mode' = 'earliest-offset'  -- Reads from beginning of topic
);

-- Test queries:
-- SELECT * FROM user_actions;  -- Stream all messages
-- SELECT COUNT(*) FROM user_actions;  -- Count messages (streaming)

