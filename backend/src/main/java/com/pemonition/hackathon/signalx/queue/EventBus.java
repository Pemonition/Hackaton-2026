package com.pemonition.hackathon.signalx.queue;

import java.util.function.Consumer;

/**
 * Queue between the simulator and the detector. Docker Compose uses RabbitMQ; the single-service
 * Render preview uses an in-memory queue with the same contract.
 */
public interface EventBus {
    enum Channel {
        /** Network events and customer contacts (simulator -> detector). */
        NETWORK,
        /** Ground truth of injected faults (simulator -> metrics only). */
        TRUTH,
        /** Fault injection commands (panel/API -> simulator). */
        CONTROL;

        public String queueName() {
            return "signalx." + name().toLowerCase();
        }
    }

    void publish(Channel channel, Object payload);

    <T> void subscribe(Channel channel, Class<T> type, Consumer<T> handler);
}
