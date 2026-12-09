package com.pemonition.hackathon.signalx;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.queue.InMemoryEventBus;
import com.pemonition.hackathon.signalx.queue.RabbitEventBus;
import com.pemonition.hackathon.signalx.topology.Topology;
import org.springframework.amqp.core.AmqpAdmin;
import org.springframework.amqp.rabbit.connection.ConnectionFactory;
import org.springframework.amqp.rabbit.core.RabbitTemplate;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class SignalxConfig {
    @Bean
    Topology topology(SignalxProperties properties) {
        return Topology.generate(properties);
    }

    @Bean
    @ConditionalOnProperty(name = "signalx.queue", havingValue = "rabbitmq")
    EventBus rabbitEventBus(RabbitTemplate template, ConnectionFactory connectionFactory, AmqpAdmin admin, ObjectMapper mapper) {
        return new RabbitEventBus(template, connectionFactory, admin, mapper);
    }

    @Bean
    @ConditionalOnProperty(name = "signalx.queue", havingValue = "memory", matchIfMissing = true)
    EventBus inMemoryEventBus() {
        return new InMemoryEventBus();
    }
}
