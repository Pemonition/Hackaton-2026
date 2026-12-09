package com.pemonition.hackathon.signalx.queue;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.annotation.PreDestroy;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.amqp.AmqpException;
import org.springframework.amqp.core.AmqpAdmin;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.core.MessageProperties;
import org.springframework.amqp.core.Queue;
import org.springframework.amqp.rabbit.connection.ConnectionFactory;
import org.springframework.amqp.rabbit.core.RabbitTemplate;
import org.springframework.amqp.rabbit.listener.SimpleMessageListenerContainer;

import java.io.IOException;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.function.Consumer;

/** RabbitMQ transport: one durable queue per channel, JSON bodies, one ordered consumer per queue. */
public class RabbitEventBus implements EventBus {
    private static final Logger log = LoggerFactory.getLogger(RabbitEventBus.class);

    private final RabbitTemplate template;
    private final ConnectionFactory connectionFactory;
    private final AmqpAdmin admin;
    private final ObjectMapper mapper;
    private final List<SimpleMessageListenerContainer> containers = new CopyOnWriteArrayList<>();
    private volatile boolean declared;

    public RabbitEventBus(RabbitTemplate template, ConnectionFactory connectionFactory, AmqpAdmin admin, ObjectMapper mapper) {
        this.template = template;
        this.connectionFactory = connectionFactory;
        this.admin = admin;
        this.mapper = mapper;
    }

    private void declareQueues() {
        if (declared) return;
        for (var channel : Channel.values()) {
            admin.declareQueue(new Queue(channel.queueName(), true));
        }
        declared = true;
    }

    @Override
    public void publish(Channel channel, Object payload) {
        try {
            declareQueues();
            var properties = new MessageProperties();
            properties.setContentType(MessageProperties.CONTENT_TYPE_JSON);
            template.send("", channel.queueName(), new Message(mapper.writeValueAsBytes(payload), properties));
        } catch (AmqpException | IOException exception) {
            log.warn("Could not publish to {}: {}", channel.queueName(), exception.getMessage());
        }
    }

    @Override
    public <T> void subscribe(Channel channel, Class<T> type, Consumer<T> handler) {
        try {
            declareQueues();
        } catch (AmqpException exception) {
            log.warn("RabbitMQ not ready yet; the listener will retry: {}", exception.getMessage());
        }
        var container = new SimpleMessageListenerContainer(connectionFactory);
        container.setQueueNames(channel.queueName());
        container.setMissingQueuesFatal(false);
        container.setConcurrentConsumers(1);
        container.setPrefetchCount(250);
        container.setMessageListener(message -> {
            try {
                handler.accept(mapper.readValue(message.getBody(), type));
            } catch (IOException exception) {
                log.warn("Discarded malformed message on {}: {}", channel.queueName(), exception.getMessage());
            }
        });
        container.start();
        containers.add(container);
    }

    @PreDestroy
    void stop() {
        containers.forEach(SimpleMessageListenerContainer::stop);
    }
}
