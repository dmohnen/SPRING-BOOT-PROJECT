# Kafka + Flink + Spring Boot Streaming Pipeline

A complete streaming data pipeline demonstrating:
- **Spring Boot** application publishing JSON messages to Kafka
- **Apache Flink** for stream processing and SQL queries
- **Apache Kafka** as the message broker

## Features

- Real-time message streaming from Spring Boot to Kafka
- Flink SQL queries on Kafka topics
- Window aggregations (Tumbling, Sliding, Cumulative, Session)
- Query results written back to Kafka topics
- Complete setup automation scripts

## Architecture

```
Spring Boot App → Kafka Topic → Flink SQL → Kafka Results Topic
```

## Quick Start

See [COMPLETE_SETUP_GUIDE.md](COMPLETE_SETUP_GUIDE.md) for detailed setup instructions.

### Prerequisites

- Podman (or Docker)
- Java 17+
- Maven
- Python 3

### Quick Setup

1. **Start Kafka:**
   ```bash
   podman run -d --name zookeeper --network kafka_default -p 2181:2181 \
     confluentinc/cp-zookeeper:7.5.0
   
   podman run -d --name kafka --network kafka_default -p 9092:9092 \
     -e KAFKA_BROKER_ID=1 \
     -e KAFKA_LISTENERS=PLAINTEXT://0.0.0.0:9092 \
     -e KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://kafka:9092 \
     -e KAFKA_ZOOKEEPER_CONNECT=zookeeper:2181 \
     confluentinc/cp-kafka:7.5.0
   ```

2. **Start Flink:**
   ```bash
   # Job Manager
   podman run -d --name flink-jobmanager --hostname flink-jobmanager \
     --network flink-network --network kafka_default -p 8081:8081 \
     flink:1.18.1-scala_2.12 jobmanager
   
   # Task Manager
   podman run -d --name flink-taskmanager-1 \
     --network flink-network --network kafka_default \
     -e JOB_MANAGER_RPC_ADDRESS=flink-jobmanager \
     flink:1.18.1-scala_2.12 taskmanager
   
   # SQL Gateway
   podman run -d --name sql-gateway \
     --network flink-network --network kafka_default -p 8083:8083 \
     flink:1.18.1-scala_2.12 \
     bash -c "bin/sql-gateway.sh start-foreground \
       -Dsql-gateway.endpoint.rest.address=0.0.0.0 \
       -Dsql-gateway.endpoint.rest.port=8083"
   ```

3. **Install Kafka Connectors:**
   ```bash
   # See COMPLETE_SETUP_GUIDE.md for detailed instructions
   ```

4. **Start Spring Boot App:**
   ```bash
   mvn spring-boot:run
   ```

## Project Structure

```
.
├── src/
│   └── main/
│       ├── java/com/example/demo/
│       │   ├── DemoApplication.java      # Main Spring Boot app
│       │   ├── model/UserAction.java     # Data model
│       │   ├── service/KafkaStreamingService.java  # Kafka producer
│       │   └── config/KafkaConfig.java   # Kafka configuration
│       └── resources/
│           └── application.properties    # App configuration
├── flink-kafka-table-working.sql        # Flink CREATE TABLE
├── flink-sql-windows-*.sql              # Window examples
├── flink-query-to-kafka-*.sql          # Query to Kafka examples
├── *.sh                                 # Setup and utility scripts
└── *.md                                 # Documentation
```

## Documentation

- **[COMPLETE_SETUP_GUIDE.md](COMPLETE_SETUP_GUIDE.md)** - Step-by-step setup guide
- **[FLINK_SQL_WINDOWS_GUIDE.md](FLINK_SQL_WINDOWS_GUIDE.md)** - Flink SQL window functions
- **[QUERY_TO_KAFKA_GUIDE.md](QUERY_TO_KAFKA_GUIDE.md)** - Querying and writing to Kafka

## Examples

### Query Kafka Topic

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

SELECT * FROM user_actions;
```

### Window Aggregation

```sql
SELECT 
    `user`,
    COUNT(*) as action_count,
    TUMBLE_START(rowtime, INTERVAL '1' MINUTE) as window_start
FROM user_actions
GROUP BY `user`, TUMBLE(rowtime, INTERVAL '1' MINUTE);
```

### Write Query Results to Kafka

```sql
CREATE TABLE results_sink (
    `user` STRING,
    action_count INT
) WITH (
    'connector' = 'kafka',
    'topic' = 'query-results',
    'properties.bootstrap.servers' = 'kafka:9092',
    'format' = 'json'
);

INSERT INTO results_sink
SELECT `user`, COUNT(*) as action_count
FROM user_actions
GROUP BY `user`;
```

## Scripts

- `setup-complete-environment.sh` - Automated setup (if available)
- `test-kafka-data-flow.sh` - Test end-to-end data flow
- `run-query-to-kafka.sh` - Run Flink SQL queries
- `fix-*.sh` - Troubleshooting scripts

## Web UIs

- **Flink Job Manager**: http://localhost:8081
- **Flink SQL Gateway**: http://localhost:8083
- **Spring Boot App**: http://localhost:8080

## Troubleshooting

Common issues and fixes are documented in [COMPLETE_SETUP_GUIDE.md](COMPLETE_SETUP_GUIDE.md).

Quick fixes:
- `./fix-kafka-port-mapping.sh` - Fix Kafka connectivity
- `./fix-sql-gateway-connection-permanent.sh` - Fix SQL Gateway connection
- `./test-kafka-data-flow.sh` - Test data flow

## License

This is a demonstration project. Use as needed.

## Contributing

Feel free to submit issues or pull requests.
