package com.example.demo.service;

import com.example.demo.model.UserAction;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Service;

import java.util.Arrays;
import java.util.List;
import java.util.Random;
import java.util.concurrent.TimeUnit;

@Service
public class KafkaStreamingService {

    private static final Logger logger = LoggerFactory.getLogger(KafkaStreamingService.class);
    
    private final KafkaTemplate<String, UserAction> kafkaTemplate;
    
    @Value("${kafka.topic.name:user-actions}")
    private String topicName;
    
    @Value("${kafka.streaming.interval.seconds:5}")
    private long intervalSeconds;
    
    @Value("${kafka.streaming.enabled:true}")
    private boolean streamingEnabled;
    
    private final Random random = new Random();
    private final List<String> sampleUsers = Arrays.asList(
        "alice", "bob", "charlie", "diana", "eve", "frank", "grace", "henry"
    );
    
    private final List<List<String>> sampleActions = Arrays.asList(
        Arrays.asList("login", "view_dashboard"),
        Arrays.asList("create_post", "upload_image"),
        Arrays.asList("like_post", "comment", "share"),
        Arrays.asList("logout"),
        Arrays.asList("search", "filter_results"),
        Arrays.asList("update_profile", "change_settings")
    );

    public KafkaStreamingService(KafkaTemplate<String, UserAction> kafkaTemplate) {
        this.kafkaTemplate = kafkaTemplate;
    }

    @Async
    public void startStreaming() {
        if (!streamingEnabled) {
            logger.info("Kafka streaming is disabled");
            return;
        }
        
        logger.info("Starting Kafka streaming service. Publishing to topic: {}, interval: {} seconds", 
                   topicName, intervalSeconds);
        
        int consecutiveFailures = 0;
        final int maxConsecutiveFailures = 5;
        
        while (streamingEnabled) {
            try {
                UserAction userAction = generateRandomUserAction();
                String key = userAction.getUser();
                
                kafkaTemplate.send(topicName, key, userAction)
                    .whenComplete((result, exception) -> {
                        if (exception != null) {
                            String errorMsg = exception.getMessage();
                            if (errorMsg != null && errorMsg.contains("UnknownHostException")) {
                                logger.error("Cannot resolve Kafka hostname. Please check your Kafka configuration. " +
                                           "If Kafka is running in Docker, you may need to set KAFKA_BOOTSTRAP_SERVERS environment variable " +
                                           "or ensure the hostname is resolvable. Error: {}", exception.getMessage());
                            } else {
                                logger.error("Failed to send message to Kafka topic: {}. Error: {}", 
                                           topicName, exception.getMessage());
                            }
                        } else {
                            logger.info("Published message to Kafka - User: {}, Actions: {}, Timestamp: {}", 
                                       userAction.getUser(), userAction.getActions(), userAction.getTimestamp());
                        }
                    });
                
                // Reset failure counter on successful send attempt
                consecutiveFailures = 0;
                Thread.sleep(TimeUnit.SECONDS.toMillis(intervalSeconds));
            } catch (InterruptedException e) {
                logger.warn("Kafka streaming service interrupted", e);
                Thread.currentThread().interrupt();
                break;
            } catch (Exception e) {
                consecutiveFailures++;
                logger.error("Error in Kafka streaming service (failure {}/{}): {}", 
                           consecutiveFailures, maxConsecutiveFailures, e.getMessage());
                
                if (consecutiveFailures >= maxConsecutiveFailures) {
                    logger.error("Too many consecutive failures. Stopping Kafka streaming service. " +
                               "Please check your Kafka connection and restart the application.");
                    break;
                }
                
                // Wait longer between retries on failure
                try {
                    Thread.sleep(TimeUnit.SECONDS.toMillis(intervalSeconds * 2));
                } catch (InterruptedException ie) {
                    Thread.currentThread().interrupt();
                    break;
                }
            }
        }
        
        logger.info("Kafka streaming service stopped");
    }

    private UserAction generateRandomUserAction() {
        String user = sampleUsers.get(random.nextInt(sampleUsers.size()));
        List<String> actions = sampleActions.get(random.nextInt(sampleActions.size()));
        return new UserAction(user, actions);
    }
}

