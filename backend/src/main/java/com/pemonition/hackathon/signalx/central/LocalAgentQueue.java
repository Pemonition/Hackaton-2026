package com.pemonition.hackathon.signalx.central;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.LinkedHashMap;
import java.util.List;

/**
 * Demo-only "local agent" queue: conversations waiting for a personalised follow-up written by Claude on the
 * presenter's PC (see {@code tools/local-agent}). Strictly additive: every customer already got the instant
 * template reply, so an item that nobody answers in time simply expires.
 * <p>
 * Manual (presenter-typed) messages always enter; automatic ones are capped per minute. A bridge claims items
 * with a lease, so two bridges never answer the same conversation twice. Pure in-memory state, unit tested.
 */
public class LocalAgentQueue {
    static final int MAX_PENDING = 50;
    static final Duration EXPIRY = Duration.ofMinutes(2);
    static final Duration LEASE = Duration.ofSeconds(60);
    /** The panel shows "connected" while a bridge polled within this window. */
    static final Duration CONNECTED_WINDOW = Duration.ofSeconds(10);

    public record Status(boolean enabled, boolean connected, long replies, int pending, Instant lastSeenAt) {}

    private static final class Item {
        final String conversationId;
        final Instant enqueuedAt;
        Instant leaseUntil;

        Item(String conversationId, Instant enqueuedAt) {
            this.conversationId = conversationId;
            this.enqueuedAt = enqueuedAt;
        }
    }

    private final int autoPerMinute;
    /** Insertion order = oldest first. */
    private final LinkedHashMap<String, Item> pending = new LinkedHashMap<>();
    private final Deque<Instant> recentAuto = new ArrayDeque<>();
    private long replies;
    private Instant lastSeenAt;

    public LocalAgentQueue(int autoPerMinute) {
        this.autoPerMinute = Math.max(0, autoPerMinute);
    }

    /**
     * Offers a conversation to the local agent. {@code manual}: typed by the presenter (never rate-limited).
     * A conversation already waiting is not added twice. When the queue is full, the oldest unclaimed item
     * makes room (the newest conversations matter most on stage).
     *
     * @return true when the conversation is (now) pending
     */
    public synchronized boolean offer(String conversationId, boolean manual, Instant now) {
        expire(now);
        if (conversationId == null) return false;
        if (pending.containsKey(conversationId)) return true;
        if (!manual) {
            while (!recentAuto.isEmpty() && recentAuto.peekFirst().isBefore(now.minusSeconds(60))) recentAuto.pollFirst();
            if (recentAuto.size() >= autoPerMinute) return false;
        }
        if (pending.size() >= MAX_PENDING && !evictOldestUnclaimed(now)) return false;
        if (!manual) recentAuto.addLast(now);
        pending.put(conversationId, new Item(conversationId, now));
        return true;
    }

    /** Claims up to {@code max} items not leased by another bridge (oldest first) and records the poll. */
    public synchronized List<String> claim(int max, Instant now) {
        lastSeenAt = now;
        expire(now);
        var claimed = new ArrayList<String>();
        for (var item : pending.values()) {
            if (claimed.size() >= max) break;
            if (item.leaseUntil != null && item.leaseUntil.isAfter(now)) continue;
            item.leaseUntil = now.plus(LEASE);
            claimed.add(item.conversationId);
        }
        return claimed;
    }

    /**
     * The bridge answered. Only an item still pending (claimed and not expired) is accepted, so a late or
     * duplicate reply is refused instead of written twice.
     */
    public synchronized boolean complete(String conversationId, Instant now) {
        expire(now);
        if (pending.remove(conversationId) == null) return false;
        replies++;
        return true;
    }

    /** The conversation can no longer be answered (e.g. evicted from memory). */
    public synchronized void drop(String conversationId) {
        pending.remove(conversationId);
    }

    public synchronized Status status(boolean enabled, Instant now) {
        expire(now);
        var connected = lastSeenAt != null && lastSeenAt.isAfter(now.minus(CONNECTED_WINDOW));
        return new Status(enabled, connected, replies, pending.size(), lastSeenAt);
    }

    private void expire(Instant now) {
        pending.values().removeIf(item -> !item.enqueuedAt.isAfter(now.minus(EXPIRY)));
    }

    private boolean evictOldestUnclaimed(Instant now) {
        var iterator = pending.values().iterator();
        while (iterator.hasNext()) {
            var item = iterator.next();
            if (item.leaseUntil == null || !item.leaseUntil.isAfter(now)) {
                iterator.remove();
                return true;
            }
        }
        return false;
    }
}
