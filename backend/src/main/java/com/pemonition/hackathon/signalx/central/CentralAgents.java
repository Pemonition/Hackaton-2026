package com.pemonition.hackathon.signalx.central;

import com.pemonition.hackathon.signalx.central.CentralModel.Conversation;
import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.Line;
import com.pemonition.hackathon.signalx.central.CentralModel.Persona;
import com.pemonition.hackathon.signalx.central.CentralModel.UpdateKind;
import com.pemonition.hackathon.signalx.central.CentralModel.Written;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.Deque;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Executor;

/**
 * The agents of the "Central SignalX" in peak mode: every customer message is answered at once, and what the
 * team does on an incident is relayed to every open conversation of that incident. Claude (when available)
 * writes at most {@code aiPerMinute} texts per minute; everything else uses the fixed templates with the same
 * facts, so nobody waits and the cost stays bounded.
 * <p>
 * Pure in-memory state (no database, no Spring), so the logic can be unit tested. Memory is bounded: only the
 * last {@code keep} conversations are kept, while the counters include every conversation ever answered.
 */
public class CentralAgents {
    /** A customer writing again within this window continues the open conversation instead of starting one. */
    static final Duration CONTINUE_WINDOW = Duration.ofMinutes(30);
    private static final int MAX_INCIDENTS = 100;

    public record Stats(
            long conversations, long massive, long isolated, long analysis, long online, long noticedBefore,
            long aiMessages, long templateMessages,
            /* Always 0 since peak mode: no contact is skipped any more. Kept for compatibility. */
            long skippedByLimit,
            /* Peak mode: customer messages answered (first messages and follow-ups). */
            long answered,
            long aiConversations, long templateConversations,
            /* Central reading the customer's first message until its reply (agents' own latency). */
            Double avgFirstResponseSeconds, Double maxFirstResponseSeconds,
            /* Customer's contact until the reply: includes the wait for the detector to correlate the outage. */
            Double avgSinceContactSeconds,
            long queueWaiting, long openConversations, long closedConversations,
            /* Incident updates (team update, root cause fixed, closing) written into open conversations. */
            long updatesRelayed, long teamUpdates) {}

    /** {@code status}: ACTIVE, ROOT_CAUSE_FIXED, CLOSED or MERGED. */
    public record IncidentDesk(UUID incidentId, String code, String causeLabel, String areaNames, String status,
                               int openConversations, int closedConversations, long updatesRelayed, int teamUpdates,
                               String lastUpdate, Instant lastUpdateAt) {}

    public record Snapshot(Stats stats, List<IncidentDesk> incidents, List<Conversation> conversations, int kept) {}

    /**
     * One customer message to answer. {@code messageAt}: when the customer wrote; {@code pickedAt}: when the
     * central read it. {@code typedText}: written by the presenter (null: the customer persona writes).
     * {@code fromQueue}: it was counted by {@link #queued(int)}.
     */
    public record Incoming(String eventId, String source, Facts facts, UUID incidentId, Instant messageAt,
                           Instant pickedAt, String typedText, boolean fromQueue) {}

    private static final class IncidentState {
        final UUID id;
        String code;
        String causeLabel;
        String areaNames;
        String status = "ACTIVE";
        long relayed;
        int teamUpdates;
        String lastUpdate;
        Instant lastUpdateAt;

        IncidentState(UUID id) {
            this.id = id;
        }
    }

    private final TemplateCentralWriter templates;
    private final CentralWriter ai;
    private final int aiPerMinute;
    private final int keep;

    /** Insertion order = order of last activity (an updated conversation moves to the end). */
    private final LinkedHashMap<String, Conversation> kept = new LinkedHashMap<>();
    private final Map<UUID, IncidentState> incidents = new LinkedHashMap<>();
    private final Deque<Instant> recentAi = new ArrayDeque<>();

    private long conversations;
    private long massive;
    private long isolated;
    private long analysis;
    private long online;
    private long noticedBefore;
    private long answered;
    private long aiConversations;
    private long templateConversations;
    private long aiMessages;
    private long templateMessages;
    private double responseSum;
    private long responseCount;
    private double responseMax;
    private double sinceContactSum;
    private long sinceContactCount;
    private long queueWaiting;
    private long updatesRelayed;
    private long teamUpdates;

    /** {@code ai}: Claude writer, or null when AI is off. */
    public CentralAgents(TemplateCentralWriter templates, CentralWriter ai, int aiPerMinute, int keep) {
        this.templates = templates;
        this.ai = ai;
        this.aiPerMinute = Math.max(0, aiPerMinute);
        this.keep = Math.max(1, keep);
    }

    public boolean aiAvailable() {
        return ai != null;
    }

    /** True when this conversation may use Claude: AI is on and the minute still has a free slot. */
    public synchronized boolean takeAiSlot(Instant now) {
        if (ai == null) return false;
        while (!recentAi.isEmpty() && recentAi.peekFirst().isBefore(now.minusSeconds(60))) recentAi.pollFirst();
        if (recentAi.size() >= aiPerMinute) return false;
        recentAi.addLast(now);
        return true;
    }

    /** Customer messages read from the database and not answered yet. */
    public synchronized void queued(int count) {
        queueWaiting += count;
    }

    /** A queued message that could not be answered (e.g. unknown customer). */
    public synchronized void dropped() {
        queueWaiting = Math.max(0, queueWaiting - 1);
    }

    /** Name, cause and areas of an incident, for the per-incident view. */
    public synchronized void describe(UUID incidentId, String code, String causeLabel, String areaNames) {
        if (incidentId == null) return;
        var state = state(incidentId);
        if (code != null) state.code = code;
        if (causeLabel != null) state.causeLabel = causeLabel;
        if (areaNames != null) state.areaNames = areaNames;
    }

    /** Answers one customer message right away. Never refuses: without an AI slot the templates answer. */
    public Conversation answer(Incoming in, boolean useAi) {
        var writer = useAi && ai != null ? ai : templates;
        var facts = in.facts();
        var persona = Persona.of(facts.customerId());
        var previous = openOf(facts.customerId(), in.messageAt());

        var lines = new ArrayList<Line>(previous == null ? List.of() : previous.lines());
        if (previous == null && facts.noticedBefore()) {
            lines.add(new Line(facts.noticeAt(), "SMS", facts.noticeText(), false));
        }
        Written customer;
        if (in.typedText() != null && !in.typedText().isBlank()) {
            customer = new Written(in.typedText().strip(), false);
        } else if (previous != null) {
            customer = templates.followUp(persona);
        } else {
            customer = writer.customerMessage(persona, facts);
        }
        var messageAt = previous != null && previous.lastAt().isAfter(in.messageAt()) ? previous.lastAt() : in.messageAt();
        lines.add(new Line(messageAt, "CUSTOMER", customer.text(), customer.ai()));
        var reply = writer.centralReply(facts, lines);
        var replyAt = Instant.now();
        lines.add(new Line(replyAt, "CENTRAL", reply.text(), reply.ai()));

        var responseSeconds = seconds(in.pickedAt(), replyAt);
        var sinceContact = seconds(in.messageAt(), replyAt);
        var incidentId = in.incidentId() != null ? in.incidentId() : previous == null ? null : previous.incidentId();

        // A customer arriving after the team acted gets the latest news right away, in the same chat.
        var standing = standing(incidentId);
        if (standing != null) {
            var extra = templates.incidentUpdate(facts, standing.kind(), standing.text(), lines);
            lines.add(new Line(Instant.now(), "CENTRAL", extra.text(), false));
        }

        var isNew = previous == null;
        var conversation = new Conversation(
                isNew ? in.eventId() : previous.id(), isNew ? in.source() : previous.source(),
                isNew ? messageAt : previous.startedAt(), facts, persona.label(), List.copyOf(lines), incidentId,
                Conversation.OPEN, isNew ? Double.valueOf(round(responseSeconds)) : previous.firstResponseSeconds(),
                (useAi && ai != null) || (!isNew && previous.aiAssisted()));
        synchronized (this) {
            if (in.fromQueue()) queueWaiting = Math.max(0, queueWaiting - 1);
            countWritten(customer);
            countWritten(reply);
            if (standing != null) templateMessages++;
            answered++;
            if (isNew) {
                conversations++;
                switch (facts.situation()) {
                    case "MASSIVE_INCIDENT" -> massive++;
                    case "ISOLATED_OUTAGE" -> isolated++;
                    case "UNDER_ANALYSIS" -> analysis++;
                    default -> online++;
                }
                if (facts.noticedBefore()) noticedBefore++;
                if (conversation.aiAssisted()) aiConversations++;
                else templateConversations++;
                responseSum += responseSeconds;
                responseCount++;
                responseMax = Math.max(responseMax, responseSeconds);
                if (!"MANUAL".equals(in.source())) {
                    sinceContactSum += sinceContact;
                    sinceContactCount++;
                }
            }
            if (incidentId != null) {
                var state = state(incidentId);
                if (state.code == null) state.code = facts.incidentCode();
                if (state.causeLabel == null) state.causeLabel = facts.causeLabel();
                if (state.areaNames == null) state.areaNames = facts.incidentAreas();
            }
            put(conversation);
        }
        return conversation;
    }

    /**
     * Relays an incident update to every open conversation of the incident; {@link UpdateKind#CLOSED} also closes
     * them. Template messages are written right here; the (few) AI ones run on {@code aiExecutor}.
     *
     * @return number of open conversations informed
     */
    public int relay(UUID incidentId, UpdateKind kind, String text, Executor aiExecutor) {
        List<Conversation> targets;
        synchronized (this) {
            var state = state(incidentId);
            switch (kind) {
                case TEAM_UPDATE -> {
                    state.teamUpdates++;
                    teamUpdates++;
                    state.lastUpdate = text;
                    state.lastUpdateAt = Instant.now();
                }
                case ROOT_CAUSE_FIXED -> {
                    if (!"CLOSED".equals(state.status)) state.status = "ROOT_CAUSE_FIXED";
                }
                case CLOSED -> state.status = "CLOSED";
            }
            targets = kept.values().stream()
                    .filter(conversation -> conversation.open() && incidentId.equals(conversation.incidentId()))
                    .toList();
        }
        for (var target : targets) {
            var useAi = takeAiSlot(Instant.now());
            Runnable task = () -> {
                var writer = useAi ? ai : templates;
                var written = writer.incidentUpdate(target.facts(), kind, text, target.lines());
                append(target.id(), incidentId, written, kind == UpdateKind.CLOSED);
            };
            if (useAi) aiExecutor.execute(task);
            else task.run();
        }
        trimIncidents();
        return targets.size();
    }

    /** Incident {@code from} was merged into {@code into}: its open conversations follow the new incident. */
    public synchronized void merge(UUID from, UUID into) {
        if (from == null || into == null || from.equals(into)) return;
        for (var entry : kept.entrySet()) {
            if (from.equals(entry.getValue().incidentId())) entry.setValue(entry.getValue().withIncident(into));
        }
        state(from).status = "MERGED";
        state(into);
    }

    /** A kept conversation by id, or null (evicted or unknown). */
    public synchronized Conversation conversation(String conversationId) {
        return kept.get(conversationId);
    }

    /** The last update the team typed for an incident, or null. */
    public synchronized String latestTeamUpdate(UUID incidentId) {
        if (incidentId == null) return null;
        var state = incidents.get(incidentId);
        return state == null ? null : state.lastUpdate;
    }

    /**
     * Appends a follow-up written by the local agent (Claude on the presenter's PC, demo only). Counted as an
     * AI text. Returns false when the conversation is no longer kept.
     */
    public synchronized boolean appendLocalAgent(String conversationId, String text) {
        var conversation = kept.get(conversationId);
        if (conversation == null) return false;
        var lines = new ArrayList<>(conversation.lines());
        lines.add(new Line(Instant.now(), "CENTRAL", text, true, Line.LOCAL_AGENT));
        put(conversation.withLines(lines));
        aiMessages++;
        return true;
    }

    public synchronized int openCount(UUID incidentId) {
        var count = 0;
        for (var conversation : kept.values()) {
            if (conversation.open() && incidentId.equals(conversation.incidentId())) count++;
        }
        return count;
    }

    /** Newest conversations first (optionally of one incident), per-incident counters and global stats. */
    public synchronized Snapshot snapshot(UUID incidentFilter, int limit) {
        var open = new HashMap<UUID, int[]>();
        long openTotal = 0;
        long closedTotal = 0;
        for (var conversation : kept.values()) {
            if (conversation.open()) openTotal++;
            else closedTotal++;
            if (conversation.incidentId() != null) {
                open.computeIfAbsent(conversation.incidentId(), key -> new int[2])[conversation.open() ? 0 : 1]++;
            }
        }
        var all = new ArrayList<>(kept.values());
        var shown = new ArrayList<Conversation>();
        for (var i = all.size() - 1; i >= 0 && shown.size() < limit; i--) {
            var conversation = all.get(i);
            if (incidentFilter == null || incidentFilter.equals(conversation.incidentId())) shown.add(conversation);
        }
        var views = new ArrayList<IncidentDesk>();
        for (var state : incidents.values()) {
            var counts = open.getOrDefault(state.id, new int[2]);
            if ("MERGED".equals(state.status) && counts[0] + counts[1] == 0) continue;
            if (counts[0] + counts[1] == 0 && state.teamUpdates == 0) continue;
            views.add(new IncidentDesk(state.id, state.code, state.causeLabel, state.areaNames, state.status,
                    counts[0], counts[1], state.relayed, state.teamUpdates, state.lastUpdate, state.lastUpdateAt));
        }
        views.sort(Comparator.comparing((IncidentDesk view) -> "CLOSED".equals(view.status()))
                .thenComparing(IncidentDesk::openConversations, Comparator.reverseOrder()));
        var stats = new Stats(conversations, massive, isolated, analysis, online, noticedBefore, aiMessages,
                templateMessages, 0, answered, aiConversations, templateConversations,
                responseCount == 0 ? null : round(responseSum / responseCount),
                responseCount == 0 ? null : round(responseMax),
                sinceContactCount == 0 ? null : round(sinceContactSum / sinceContactCount),
                queueWaiting, openTotal, closedTotal, updatesRelayed, teamUpdates);
        return new Snapshot(stats, List.copyOf(views), List.copyOf(shown), kept.size());
    }

    private record Standing(UpdateKind kind, String text) {}

    private synchronized Standing standing(UUID incidentId) {
        if (incidentId == null) return null;
        var state = incidents.get(incidentId);
        if (state == null) return null;
        if ("ROOT_CAUSE_FIXED".equals(state.status)) return new Standing(UpdateKind.ROOT_CAUSE_FIXED, null);
        if (state.lastUpdate != null) return new Standing(UpdateKind.TEAM_UPDATE, state.lastUpdate);
        return null;
    }

    private synchronized Conversation openOf(String customerId, Instant now) {
        Conversation found = null;
        for (var conversation : kept.values()) {
            if (conversation.open() && conversation.facts().customerId().equals(customerId)
                    && conversation.lastAt().isAfter(now.minus(CONTINUE_WINDOW))) {
                found = conversation; // keep the most recent one
            }
        }
        return found;
    }

    private synchronized void append(String conversationId, UUID incidentId, Written written, boolean close) {
        var conversation = kept.get(conversationId);
        countWritten(written);
        if (conversation == null) return; // evicted meanwhile
        var lines = new ArrayList<>(conversation.lines());
        lines.add(new Line(Instant.now(), "CENTRAL", written.text(), written.ai()));
        var updated = conversation.withLines(lines);
        if (close) updated = updated.withStatus(Conversation.CLOSED);
        put(updated);
        updatesRelayed++;
        state(incidentId).relayed++;
    }

    private void countWritten(Written written) {
        if (written.ai()) aiMessages++;
        else templateMessages++;
    }

    private void put(Conversation conversation) {
        kept.remove(conversation.id());
        kept.put(conversation.id(), conversation);
        while (kept.size() > keep) {
            var eldest = kept.keySet().iterator().next();
            kept.remove(eldest);
        }
    }

    private IncidentState state(UUID incidentId) {
        return incidents.computeIfAbsent(incidentId, IncidentState::new);
    }

    private synchronized void trimIncidents() {
        if (incidents.size() <= MAX_INCIDENTS) return;
        var used = new java.util.HashSet<UUID>();
        kept.values().forEach(conversation -> used.add(conversation.incidentId()));
        var iterator = incidents.values().iterator();
        while (iterator.hasNext() && incidents.size() > MAX_INCIDENTS) {
            var state = iterator.next();
            if (!used.contains(state.id) && !"ACTIVE".equals(state.status)) iterator.remove();
        }
    }

    private static double seconds(Instant from, Instant to) {
        if (from == null || to == null) return 0;
        return Math.max(0, Duration.between(from, to).toNanos() / 1_000_000_000.0);
    }

    private static double round(double value) {
        return Math.round(value * 1000) / 1000.0;
    }
}
