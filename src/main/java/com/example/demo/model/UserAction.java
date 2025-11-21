package com.example.demo.model;

import com.fasterxml.jackson.annotation.JsonProperty;
import java.time.Instant;
import java.util.List;

public class UserAction {
    
    @JsonProperty("user")
    private String user;
    
    @JsonProperty("actions")
    private List<String> actions;
    
    @JsonProperty("timestamp")
    private long timestamp;
    
    public UserAction() {
    }
    
    public UserAction(String user, List<String> actions) {
        this.user = user;
        this.actions = actions;
        this.timestamp = Instant.now().toEpochMilli();
    }
    
    public String getUser() {
        return user;
    }
    
    public void setUser(String user) {
        this.user = user;
    }
    
    public List<String> getActions() {
        return actions;
    }
    
    public void setActions(List<String> actions) {
        this.actions = actions;
    }
    
    public long getTimestamp() {
        return timestamp;
    }
    
    public void setTimestamp(long timestamp) {
        this.timestamp = timestamp;
    }
    
    @Override
    public String toString() {
        return "UserAction{" +
                "user='" + user + '\'' +
                ", actions=" + actions +
                ", timestamp=" + timestamp +
                '}';
    }
}

