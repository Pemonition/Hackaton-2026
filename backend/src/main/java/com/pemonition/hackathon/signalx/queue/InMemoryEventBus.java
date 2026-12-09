package com.pemonition.hackathon.signalx.queue;

import jakarta.annotation.PreDestroy;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.function.Consumer;

/** One ordered worker per channel, inside the same JVM. Used when no broker is available. */
public class InMemoryEventBus implements EventBus {
    private static final Logger log = LoggerFactory.getLogger(InMemoryEventBus.class);

    private final Map<Channel, List<Consumer<Object>>> handlers = new EnumMap<>(Channel.class);
    private final Map<Channel, ExecutorService> workers = new EnumMap<>(Channel.class);

    public InMemoryEventBus() {
        for (var channel : Channel.values()) {
            handlers.put(channel, new CopyOnWriteArrayList<>());
            workers.put(channel, Executors.newSingleThreadExecutor(runnable -> {
                var thread = new Thread(runnable, "queue-" + channel.queueName());
                thread.setDaemon(true);
                return thread;
            }));
        }
    }

    @Override
    public void publish(Channel channel, Object payload) {
        workers.get(channel).execute(() -> handlers.get(channel).forEach(handler -> {
            try {
                handler.accept(payload);
            } catch (RuntimeException exception) {
                log.error("Handler failed on {}", channel.queueName(), exception);
            }
        }));
    }

    @Override
    @SuppressWarnings("unchecked")
    public <T> void subscribe(Channel channel, Class<T> type, Consumer<T> handler) {
        handlers.get(channel).add(payload -> handler.accept((T) payload));
    }

    @PreDestroy
    void stop() {
        workers.values().forEach(ExecutorService::shutdownNow);
    }
}
