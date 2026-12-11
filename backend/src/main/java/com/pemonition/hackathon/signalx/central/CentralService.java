package com.pemonition.hackathon.signalx.central;

import com.anthropic.client.okhttp.AnthropicOkHttpClient;
import com.pemonition.hackathon.signalx.central.CentralModel.Conversation;
import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.Line;
import com.pemonition.hackathon.signalx.central.CentralModel.Persona;
import com.pemonition.hackathon.signalx.contract.Contract;
import com.pemonition.hackathon.signalx.contract.Contract.EventType;
import com.pemonition.hackathon.signalx.contract.Contract.NetworkEvent;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.queue.EventBus.Channel;
import com.pemonition.hackathon.signalx.web.SupportController;
import jakarta.annotation.PreDestroy;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnExpression;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicLong;

/**
 * Post-demo extra "Central SignalX". It reads the customer contacts the detector already processed (from the
 * database, so it never competes with the detector for queue messages), looks up the same facts as the support
 * desk and builds a WhatsApp-style conversation: the proactive SMS (if any), the customer's message and the
 * central's reply. The presenter can also write as any customer. Conversations live in memory only.
 */
@Service
@ConditionalOnExpression("${signalx.detector.enabled:false} and ${signalx.central.enabled:true}")
public class CentralService {
    private static final Logger log = LoggerFactory.getLogger(CentralService.class);
    /** Give the detector time to classify a contact before we read its situation. */
    private static final Duration SETTLE = Duration.ofSeconds(4);
    private static final Duration MANUAL_THREAD = Duration.ofMinutes(15);
    private static final int FEED_SIZE = 30;
    static final String MANUAL_PREFIX = "central-";

    public record Stats(long conversations, long massive, long isolated, long analysis, long online,
                        long noticedBefore, long aiMessages, long templateMessages, long skippedByLimit) {}

    public record Feed(boolean aiActive, String customerModel, String agentModel, int autoPerMinute, Stats stats,
                       List<Conversation> conversations) {}

    private final JdbcTemplate jdbc;
    private final SupportController support;
    private final EventBus bus;
    private final CentralWriter writer;
    private final String customerModel;
    private final String agentModel;
    private final int autoPerMinute;
    private final ScheduledExecutorService poller = Executors.newSingleThreadScheduledExecutor(runnable -> {
        var thread = new Thread(runnable, "central-poller");
        thread.setDaemon(true);
        return thread;
    });
    private final ExecutorService workers = Executors.newFixedThreadPool(2, runnable -> {
        var thread = new Thread(runnable, "central-writer");
        thread.setDaemon(true);
        return thread;
    });

    private final Deque<Conversation> feed = new ArrayDeque<>();
    private final Deque<Instant> recentAuto = new ArrayDeque<>();
    private Instant lastSeen = Instant.now();
    private long conversations;
    private long massive;
    private long isolated;
    private long analysis;
    private long online;
    private long noticedBefore;
    private long skippedByLimit;
    private final AtomicLong aiMessages = new AtomicLong();
    private final AtomicLong templateMessages = new AtomicLong();

    public CentralService(JdbcTemplate jdbc, SupportController support, EventBus bus,
                          @Value("${signalx.central.ai-enabled:false}") boolean aiEnabled,
                          @Value("${signalx.central.customer-model:claude-haiku-5-5}") String customerModel,
                          @Value("${signalx.central.agent-model:claude-opus-5-5}") String agentModel,
                          @Value("${signalx.central.auto-per-minute:4}") int autoPerMinute) {
        this.jdbc = jdbc;
        this.support = support;
        this.bus = bus;
        this.customerModel = customerModel;
        this.agentModel = agentModel;
        this.autoPerMinute = Math.max(0, autoPerMinute);
        var templates = new TemplateCentralWriter();
        var key = System.getenv("ANTHROPIC_API_KEY");
        if (aiEnabled && key != null && !key.isBlank()) {
            var client = AnthropicOkHttpClient.builder().fromEnv().timeout(Duration.ofSeconds(25)).maxRetries(1).build();
            this.writer = new ClaudeCentralWriter(client, customerModel, agentModel, templates);
            log.info("Central SignalX: AI on (customer {}, central {})", customerModel, agentModel);
        } else {
            this.writer = templates;
            log.info("Central SignalX: templates only (set SIGNALX_AI_ENABLED=true and ANTHROPIC_API_KEY for AI)");
        }
        poller.scheduleWithFixedDelay(this::pollSafely, 5, 3, TimeUnit.SECONDS);
    }

    @PreDestroy
    void stop() {
        poller.shutdownNow();
        workers.shutdownNow();
    }

    public synchronized Feed feed() {
        var stats = new Stats(conversations, massive, isolated, analysis, online, noticedBefore,
                aiMessages.get(), templateMessages.get(), skippedByLimit);
        return new Feed(writer.ai(), customerModel, agentModel, autoPerMinute, stats, List.copyOf(feed));
    }

    /**
     * The presenter writes as a customer (blank text: the customer persona writes it). The contact also goes to
     * the detector, like the customer portal does, so it counts in triage and metrics.
     */
    public Conversation manualMessage(String customerId, String text) {
        var lookup = support.lookup(customerId);
        var facts = facts(lookup, null);
        var now = Instant.now();
        var eventId = MANUAL_PREFIX + UUID.randomUUID().toString().replace("-", "");
        bus.publish(Channel.NETWORK, new NetworkEvent(Contract.SCHEMA_VERSION, eventId, EventType.CUSTOMER_CONTACT,
                facts.customerId(), null, null, now));

        var previous = continuable(facts.customerId(), now);
        var lines = new ArrayList<Line>(previous == null ? List.of() : previous.lines());
        if (previous == null && facts.noticedBefore()) {
            lines.add(new Line(facts.noticeAt(), "SMS", facts.noticeText(), false));
        }
        var persona = Persona.of(facts.customerId());
        var customerText = text == null || text.isBlank() ? count(writer.customerMessage(persona, facts))
                : new CentralModel.Written(text.strip(), false);
        lines.add(new Line(now, "CUSTOMER", customerText.text(), customerText.ai()));
        var reply = count(writer.centralReply(facts, lines));
        lines.add(new Line(Instant.now(), "CENTRAL", reply.text(), reply.ai()));
        var conversation = new Conversation(previous == null ? eventId : previous.id(), "MANUAL",
                previous == null ? now : previous.startedAt(), facts, persona.label(), List.copyOf(lines));
        store(conversation, previous == null);
        return conversation;
    }

    private synchronized Conversation continuable(String customerId, Instant now) {
        for (var conversation : feed) {
            if ("MANUAL".equals(conversation.source()) && conversation.facts().customerId().equals(customerId)
                    && conversation.lines().getLast().at().isAfter(now.minus(MANUAL_THREAD))) {
                return conversation;
            }
        }
        return null;
    }

    private void pollSafely() {
        try {
            poll();
        } catch (RuntimeException exception) {
            log.warn("Central poll failed: {}", exception.getMessage());
        }
    }

    private void poll() {
        var until = Instant.now().minus(SETTLE);
        Instant from;
        synchronized (this) {
            from = lastSeen;
        }
        if (!until.isAfter(from)) return;
        record Contact(String eventId, String customerId, Instant occurredAt, Instant receivedAt) {}
        var contacts = jdbc.query("""
                SELECT event_id, customer_id, occurred_at, received_at FROM customer_contacts
                WHERE received_at > ? AND received_at <= ? ORDER BY received_at LIMIT 50""",
                (rs, n) -> new Contact(rs.getString(1), rs.getString(2), rs.getTimestamp(3).toInstant(),
                        rs.getTimestamp(4).toInstant()),
                Timestamp.from(from), Timestamp.from(until));
        synchronized (this) {
            lastSeen = contacts.isEmpty() ? until : contacts.getLast().receivedAt();
        }
        for (var contact : contacts) {
            if (contact.eventId().startsWith(MANUAL_PREFIX)) continue;
            if (!takeAutoSlot()) continue;
            workers.execute(() -> {
                try {
                    autoConversation(contact.eventId(), contact.customerId(), contact.occurredAt());
                } catch (RuntimeException exception) {
                    log.warn("Central conversation failed for {}: {}", contact.customerId(), exception.getMessage());
                }
            });
        }
    }

    private synchronized boolean takeAutoSlot() {
        var now = Instant.now();
        while (!recentAuto.isEmpty() && recentAuto.peekFirst().isBefore(now.minusSeconds(60))) recentAuto.pollFirst();
        if (recentAuto.size() >= autoPerMinute) {
            skippedByLimit++;
            return false;
        }
        recentAuto.addLast(now);
        return true;
    }

    private void autoConversation(String eventId, String customerId, Instant occurredAt) {
        var facts = facts(support.lookup(customerId), occurredAt);
        var persona = Persona.of(facts.customerId());
        var lines = new ArrayList<Line>();
        if (facts.noticedBefore()) lines.add(new Line(facts.noticeAt(), "SMS", facts.noticeText(), false));
        var customerText = count(writer.customerMessage(persona, facts));
        lines.add(new Line(occurredAt, "CUSTOMER", customerText.text(), customerText.ai()));
        var reply = count(writer.centralReply(facts, lines));
        lines.add(new Line(Instant.now(), "CENTRAL", reply.text(), reply.ai()));
        store(new Conversation(eventId, "AUTO", occurredAt, facts, persona.label(), List.copyOf(lines)), true);
    }

    private CentralModel.Written count(CentralModel.Written written) {
        (written.ai() ? aiMessages : templateMessages).incrementAndGet();
        return written;
    }

    private synchronized void store(Conversation conversation, boolean isNew) {
        feed.removeIf(existing -> existing.id().equals(conversation.id()));
        feed.addFirst(conversation);
        while (feed.size() > FEED_SIZE) feed.pollLast();
        if (!isNew) return;
        conversations++;
        switch (conversation.facts().situation()) {
            case "MASSIVE_INCIDENT" -> massive++;
            case "ISOLATED_OUTAGE" -> isolated++;
            case "UNDER_ANALYSIS" -> analysis++;
            default -> online++;
        }
        if (conversation.facts().noticedBefore()) noticedBefore++;
    }

    /** {@code contactAt}: only an SMS sent before this instant counts as "received before writing". */
    static Facts facts(SupportController.CustomerLookup lookup, Instant contactAt) {
        var limit = contactAt == null ? Instant.now() : contactAt;
        var incident = lookup.activeIncident();
        SupportController.Notice notice = null;
        // Only the start notice of the incident affecting the customer now (not one from an older failure).
        if (incident != null) {
            for (var candidate : lookup.recentNotices()) {
                if ("START".equals(candidate.kind()) && !candidate.sentAt().isAfter(limit)
                        && !candidate.sentAt().isBefore(incident.openedAt())) {
                    notice = candidate;
                    break;
                }
            }
        }
        return new Facts(lookup.customerId(), lookup.name(), lookup.area(), lookup.offline(), lookup.offlineSince(),
                lookup.situation(),
                incident == null ? null : incident.code(),
                incident == null ? null : incident.causeLabel(),
                incident == null ? null : incident.areaNames(),
                lookup.restoration() == null ? null : lookup.restoration().label(),
                notice == null ? null : notice.message(),
                notice == null ? null : notice.sentAt());
    }
}
