package com.pemonition.hackathon.signalx.central;

import com.anthropic.client.okhttp.AnthropicOkHttpClient;
import com.pemonition.hackathon.signalx.central.CentralModel.Conversation;
import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.UpdateKind;
import com.pemonition.hackathon.signalx.contract.Contract;
import com.pemonition.hackathon.signalx.contract.Contract.EventType;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.contract.Contract.NetworkEvent;
import com.pemonition.hackathon.signalx.incident.FieldOrderSuggester;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.queue.EventBus.Channel;
import com.pemonition.hackathon.signalx.web.SupportController;
import jakarta.annotation.PreDestroy;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnExpression;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

/**
 * Post-demo extra "Central SignalX". It reads the customer contacts the detector already processed (from the
 * database, so it never competes with the detector for queue messages), looks up the same facts as the support
 * desk and answers every one of them at once (peak mode, see {@link CentralAgents}): the proactive SMS (if any),
 * the customer's message and the central's reply. It also polls the incident timeline, so what the team does
 * (an update typed by the operator, root cause fixed, incident normalized) reaches every open conversation of
 * the incident. The presenter can also write as any customer. Conversations live in memory only.
 */
@Service
@ConditionalOnExpression("${signalx.detector.enabled:false} and ${signalx.central.enabled:true}")
public class CentralService {
    private static final Logger log = LoggerFactory.getLogger(CentralService.class);
    /** Give the detector time to classify a contact before we read its situation. */
    private static final Duration SETTLE = Duration.ofSeconds(4);
    /** Conversations returned by the feed (newest first); all of them are counted. */
    static final int FEED_SIZE = 48;
    /** Conversations kept in memory (open ones receive incident updates). */
    static final int KEEP = 2000;
    private static final int CONTACT_BATCH = 200;
    private static final int MAX_BATCHES_PER_POLL = 25;
    private static final Duration TIMELINE_WINDOW = Duration.ofHours(2);
    static final String MANUAL_PREFIX = "central-";
    public static final String TEAM_UPDATE = "TEAM_UPDATE";
    static final String TEAM_UPDATE_PREFIX = "Equipe informou a central: ";

    public record Feed(boolean aiActive, String customerModel, String agentModel, int autoPerMinute,
                       CentralAgents.Stats stats, List<Conversation> conversations,
                       /* Peak mode (additive). */
                       List<CentralAgents.IncidentDesk> incidents, int keptConversations, int feedSize,
                       /* Demo-only local agent (Claude on the presenter's PC); additive, off by default. */
                       LocalAgentQueue.Status localAgent) {}

    /** What the local agent needs to write a follow-up: only facts the system computed, plus the chat so far. */
    public record LocalAgentItem(String conversationId, String customerId, String customerLabel, String persona,
                                 String personaDescription, String situation, String incidentCode,
                                 String causeLabel, String areas, String restoration, String fieldTeam,
                                 boolean smsNoticeSent, String latestTeamUpdate,
                                 List<LocalAgentLine> lines) {}

    public record LocalAgentLine(String from, String text) {}

    public record UpdateResult(UUID incidentId, String code, int openConversations, String message) {}

    private record Contact(String eventId, String customerId, Instant occurredAt, Instant receivedAt) {}

    private record TimelineRow(long id, UUID incidentId, String type, String message, String status, UUID mergedInto) {}

    private final JdbcTemplate jdbc;
    private final SupportController support;
    private final EventBus bus;
    private final CentralAgents agents;
    private final String customerModel;
    private final String agentModel;
    private final int autoPerMinute;
    private final boolean localAgentEnabled;
    private final LocalAgentQueue localAgent;
    private final ScheduledExecutorService poller = Executors.newSingleThreadScheduledExecutor(runnable -> {
        var thread = new Thread(runnable, "central-poller");
        thread.setDaemon(true);
        return thread;
    });
    /** Only the (few) AI texts run here; templates are written on the poller thread at once. */
    private final ExecutorService workers = Executors.newFixedThreadPool(2, runnable -> {
        var thread = new Thread(runnable, "central-writer");
        thread.setDaemon(true);
        return thread;
    });

    private final Map<UUID, String> fieldTeams = new ConcurrentHashMap<>();
    private final LinkedHashSet<Long> handledTimeline = new LinkedHashSet<>();
    private Instant cursorAt = Instant.now();
    private String cursorId = "";
    private long timelineFloor = -1;

    public CentralService(JdbcTemplate jdbc, SupportController support, EventBus bus,
                          @Value("${signalx.central.ai-enabled:false}") boolean aiEnabled,
                          @Value("${signalx.central.customer-model:claude-haiku-5-5}") String customerModel,
                          @Value("${signalx.central.agent-model:claude-opus-5-5}") String agentModel,
                          @Value("${signalx.central.auto-per-minute:4}") int autoPerMinute,
                          @Value("${signalx.central.local-agent.enabled:false}") boolean localAgentEnabled,
                          @Value("${signalx.central.local-agent.per-minute:6}") int localAgentPerMinute) {
        this.jdbc = jdbc;
        this.support = support;
        this.bus = bus;
        this.customerModel = customerModel;
        this.agentModel = agentModel;
        this.autoPerMinute = Math.max(0, autoPerMinute);
        var templates = new TemplateCentralWriter();
        CentralWriter ai = null;
        var key = System.getenv("ANTHROPIC_API_KEY");
        if (aiEnabled && key != null && !key.isBlank()) {
            var client = AnthropicOkHttpClient.builder().fromEnv().timeout(Duration.ofSeconds(25)).maxRetries(1).build();
            ai = new ClaudeCentralWriter(client, customerModel, agentModel, templates);
            log.info("Central SignalX: AI on for up to {} conversations/min (customer {}, central {}); templates answer the rest",
                    this.autoPerMinute, customerModel, agentModel);
        } else {
            log.info("Central SignalX: templates only (set SIGNALX_AI_ENABLED=true and ANTHROPIC_API_KEY for AI)");
        }
        this.agents = new CentralAgents(templates, ai, this.autoPerMinute, KEEP);
        this.localAgentEnabled = localAgentEnabled;
        this.localAgent = new LocalAgentQueue(localAgentPerMinute);
        if (localAgentEnabled) {
            log.info("Central SignalX: local agent bridge on (demo only; up to {} automatic conversations/min)",
                    Math.max(0, localAgentPerMinute));
        }
        poller.scheduleWithFixedDelay(this::pollSafely, 5, 3, TimeUnit.SECONDS);
    }

    @PreDestroy
    void stop() {
        poller.shutdownNow();
        workers.shutdownNow();
    }

    /** {@code incidentId}: only conversations of that incident (null: all). */
    public Feed feed(UUID incidentId) {
        var snapshot = agents.snapshot(incidentId, FEED_SIZE);
        return new Feed(agents.aiAvailable(), customerModel, agentModel, autoPerMinute, snapshot.stats(),
                snapshot.conversations(), snapshot.incidents(), snapshot.kept(), FEED_SIZE,
                localAgent.status(localAgentEnabled, Instant.now()));
    }

    public boolean localAgentEnabled() {
        return localAgentEnabled;
    }

    /** Claims up to {@code max} conversations for the local agent (each leased for a minute). */
    public List<LocalAgentItem> claimLocalAgent(int max) {
        requireLocalAgent();
        var items = new java.util.ArrayList<LocalAgentItem>();
        for (var id : localAgent.claim(max, Instant.now())) {
            var conversation = agents.conversation(id);
            if (conversation == null) {
                localAgent.drop(id);
                continue;
            }
            var facts = conversation.facts();
            var persona = CentralModel.Persona.of(facts.customerId());
            var label = facts.firstName().isEmpty() ? facts.customerId() : facts.firstName() + " (" + facts.customerId() + ")";
            items.add(new LocalAgentItem(id, facts.customerId(), label, persona.label(), persona.description(),
                    facts.situation(), facts.incidentCode(), facts.causeLabel(), facts.incidentAreas(),
                    facts.restorationLabel(), facts.fieldTeam(), facts.noticedBefore(),
                    agents.latestTeamUpdate(conversation.incidentId()),
                    conversation.lines().stream().map(line -> new LocalAgentLine(line.from(), line.text())).toList()));
        }
        return items;
    }

    /** The local agent's follow-up. {@code text} must already be validated. */
    public Conversation localAgentReply(String conversationId, String text) {
        requireLocalAgent();
        if (agents.conversation(conversationId) == null) {
            localAgent.drop(conversationId);
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Conversa não encontrada.");
        }
        if (!localAgent.complete(conversationId, Instant.now())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Conversa não está pendente para o agente local.");
        }
        agents.appendLocalAgent(conversationId, text);
        return agents.conversation(conversationId);
    }

    private void requireLocalAgent() {
        if (!localAgentEnabled) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Agente local desligado.");
    }

    private void offerLocalAgent(Conversation conversation, boolean manual) {
        if (localAgentEnabled && conversation != null) localAgent.offer(conversation.id(), manual, Instant.now());
    }

    /**
     * The presenter writes as a customer (blank text: the customer persona writes it). The contact also goes to
     * the detector, like the customer portal does, so it counts in triage and metrics. Typed by hand, so it
     * may always use the AI when it is on (it does not take one of the automatic slots).
     */
    public Conversation manualMessage(String customerId, String text) {
        var now = Instant.now();
        var lookup = support.lookup(customerId);
        var facts = withFieldTeam(facts(lookup, null), lookup);
        var eventId = MANUAL_PREFIX + UUID.randomUUID().toString().replace("-", "");
        bus.publish(Channel.NETWORK, new NetworkEvent(Contract.SCHEMA_VERSION, eventId, EventType.CUSTOMER_CONTACT,
                facts.customerId(), null, null, now));
        var incidentId = describe(lookup);
        var conversation = agents.answer(new CentralAgents.Incoming(eventId, "MANUAL", facts, incidentId, now, now,
                text, false), agents.aiAvailable());
        offerLocalAgent(conversation, true);
        return conversation;
    }

    /**
     * The team informs the agents: the text goes to the incident timeline ({@value #TEAM_UPDATE}) and the agents
     * relay it to every open conversation of the incident (the timeline poll does it, right away).
     */
    public UpdateResult teamUpdate(UUID incidentId, String text) {
        var rows = jdbc.query("SELECT code, status FROM incidents WHERE id = ?",
                (rs, i) -> new String[]{rs.getString(1), rs.getString(2)}, incidentId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Ocorrência não encontrada.");
        var code = rows.getFirst()[0];
        if (!"ACTIVE".equals(rows.getFirst()[1])) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "A ocorrência %s já está encerrada: não há atendimentos abertos para informar.".formatted(code));
        }
        var clean = text.strip().replaceAll("\\s+", " ");
        jdbc.update("INSERT INTO incident_timeline (incident_id, at, type, message) VALUES (?, ?, ?, ?)",
                incidentId, Timestamp.from(Instant.now()), TEAM_UPDATE, TEAM_UPDATE_PREFIX + clean);
        var open = agents.openCount(incidentId);
        poller.execute(this::pollTimelineSafely);
        return new UpdateResult(incidentId, code, open,
                "Atualização registrada na linha do tempo de %s e repassada pelos agentes a %d conversa(s) aberta(s)."
                        .formatted(code, open));
    }

    private void pollSafely() {
        try {
            pollContacts();
        } catch (RuntimeException exception) {
            log.warn("Central contact poll failed: {}", exception.getMessage());
        }
        pollTimelineSafely();
    }

    private void pollTimelineSafely() {
        try {
            pollTimeline();
        } catch (RuntimeException exception) {
            log.warn("Central timeline poll failed: {}", exception.getMessage());
        }
    }

    /**
     * Reads every settled contact since the last one handled, in (received_at, event_id) order, so a burst of
     * hundreds of contacts with the same timestamp is processed across batches without losing any.
     */
    private void pollContacts() {
        var until = Instant.now().minus(SETTLE);
        for (var batch = 0; batch < MAX_BATCHES_PER_POLL; batch++) {
            if (until.isBefore(cursorAt)) return;
            var contacts = jdbc.query("""
                    SELECT event_id, customer_id, occurred_at, received_at FROM customer_contacts
                    WHERE (received_at > ? OR (received_at = ? AND event_id > ?)) AND received_at <= ?
                    ORDER BY received_at, event_id LIMIT ?""",
                    (rs, n) -> new Contact(rs.getString(1), rs.getString(2), rs.getTimestamp(3).toInstant(),
                            rs.getTimestamp(4).toInstant()),
                    Timestamp.from(cursorAt), Timestamp.from(cursorAt), cursorId, Timestamp.from(until), CONTACT_BATCH);
            if (contacts.isEmpty()) return;
            var last = contacts.getLast();
            cursorAt = last.receivedAt();
            cursorId = last.eventId();
            var automatic = contacts.stream().filter(contact -> !contact.eventId().startsWith(MANUAL_PREFIX)).toList();
            agents.queued(automatic.size());
            for (var contact : automatic) answerContact(contact);
            if (contacts.size() < CONTACT_BATCH) return;
        }
    }

    private void answerContact(Contact contact) {
        var useAi = agents.takeAiSlot(Instant.now());
        Runnable task = () -> {
            try {
                var pickedAt = Instant.now();
                var lookup = support.lookup(contact.customerId());
                var facts = withFieldTeam(facts(lookup, contact.occurredAt()), lookup);
                var incidentId = describe(lookup);
                var conversation = agents.answer(new CentralAgents.Incoming(contact.eventId(), "AUTO", facts,
                        incidentId, contact.occurredAt(), pickedAt, null, true), useAi);
                offerLocalAgent(conversation, false);
            } catch (RuntimeException exception) {
                agents.dropped();
                log.warn("Central conversation failed for {}: {}", contact.customerId(), exception.getMessage());
            }
        };
        if (useAi) workers.execute(task);
        else task.run();
    }

    /**
     * Relays what happened on incidents to their open conversations. Only rows written after this service
     * started are considered; each row is handled once (ids are tracked, so a row committed late is not lost).
     */
    private void pollTimeline() {
        if (timelineFloor < 0) {
            var max = jdbc.queryForObject("SELECT coalesce(max(id), 0) FROM incident_timeline", Long.class);
            timelineFloor = max == null ? 0 : max;
            return;
        }
        var rows = jdbc.query("""
                SELECT t.id, t.incident_id, t.type, t.message, i.status, i.merged_into
                FROM incident_timeline t JOIN incidents i ON i.id = t.incident_id
                WHERE t.id > ? AND t.at > ?
                  AND t.type IN ('TEAM_UPDATE', 'ROOT_CAUSE_FIXED', 'RESTORED', 'CLOSED_ON_RESTART', 'MERGED')
                ORDER BY t.id LIMIT 500""",
                (rs, n) -> new TimelineRow(rs.getLong(1), rs.getObject(2, UUID.class), rs.getString(3),
                        rs.getString(4), rs.getString(5), rs.getObject(6, UUID.class)),
                timelineFloor, Timestamp.from(Instant.now().minus(TIMELINE_WINDOW)));
        for (var row : rows) {
            if (handledTimeline.contains(row.id())) continue;
            handledTimeline.add(row.id());
            while (handledTimeline.size() > 10_000) handledTimeline.remove(handledTimeline.iterator().next());
            var informed = switch (row.type()) {
                case TEAM_UPDATE -> agents.relay(row.incidentId(), UpdateKind.TEAM_UPDATE,
                        stripPrefix(row.message()), workers);
                case "ROOT_CAUSE_FIXED" -> agents.relay(row.incidentId(), UpdateKind.ROOT_CAUSE_FIXED, null, workers);
                case "RESTORED", "CLOSED_ON_RESTART" -> agents.relay(row.incidentId(), UpdateKind.CLOSED, null, workers);
                case "MERGED" -> {
                    // Written for both incidents; only the absorbed one has merged_into.
                    if (row.mergedInto() != null) agents.merge(row.incidentId(), row.mergedInto());
                    yield 0;
                }
                default -> 0;
            };
            if (informed > 0) log.info("Central: {} relayed to {} open conversation(s)", row.type(), informed);
        }
    }

    static String stripPrefix(String message) {
        return message != null && message.startsWith(TEAM_UPDATE_PREFIX)
                ? message.substring(TEAM_UPDATE_PREFIX.length()) : message;
    }

    private UUID describe(SupportController.CustomerLookup lookup) {
        var incident = lookup.activeIncident();
        if (incident == null) return null;
        agents.describe(incident.id(), incident.code(), incident.causeLabel(), incident.areaNames());
        return incident.id();
    }

    /** The crew of the incident's single field order, from the same suggester as the incident screen. */
    private Facts withFieldTeam(Facts facts, SupportController.CustomerLookup lookup) {
        var incident = lookup.activeIncident();
        if (incident == null) return facts;
        if (fieldTeams.size() > 500) fieldTeams.clear();
        var team = fieldTeams.computeIfAbsent(incident.id(), id -> {
            try {
                var rows = jdbc.query("""
                        SELECT probable_cause, root_node_type, root_node_id, root_node_name, area_names
                        FROM incidents WHERE id = ?""",
                        (rs, n) -> FieldOrderSuggester.suggest(FaultCause.valueOf(rs.getString(1)), rs.getString(2),
                                rs.getString(3), rs.getString(4), rs.getString(5)).team(), id);
                return rows.isEmpty() ? "" : rows.getFirst();
            } catch (RuntimeException exception) {
                return "";
            }
        });
        return team == null || team.isEmpty() ? facts : facts.withFieldTeam(team);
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
                notice == null ? null : notice.sentAt(),
                null);
    }
}
