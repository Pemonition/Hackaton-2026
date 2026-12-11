package com.pemonition.hackathon.signalx.central;

import java.time.Instant;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

/**
 * Types of the "Central SignalX" extra: a simulated WhatsApp-style conversation between a synthetic customer
 * and the support desk. Every fact in a reply comes from {@link Facts}, which the system computes; a writer
 * (fixed templates or Claude) only turns those facts into a message.
 */
public final class CentralModel {
    private CentralModel() {}

    /** What the system knows about the customer when the message arrives (same data as the support lookup). */
    public record Facts(
            String customerId,
            String customerName,
            String area,
            boolean offline,
            Instant offlineSince,
            /* MASSIVE_INCIDENT, ISOLATED_OUTAGE, UNDER_ANALYSIS or ONLINE */
            String situation,
            String incidentCode,
            String causeLabel,
            String incidentAreas,
            String restorationLabel,
            /* Proactive SMS sent before the customer wrote, or null. */
            String noticeText,
            Instant noticeAt,
            /* Crew of the incident's single field order (e.g. "Equipe de fibra"), or null. */
            String fieldTeam) {

        public String firstName() {
            var name = customerName == null ? "" : customerName.trim();
            var space = name.indexOf(' ');
            return space > 0 ? name.substring(0, space) : name;
        }

        public boolean noticedBefore() {
            return noticeText != null;
        }

        public Facts withFieldTeam(String team) {
            return new Facts(customerId, customerName, area, offline, offlineSince, situation, incidentCode, causeLabel,
                    incidentAreas, restorationLabel, noticeText, noticeAt, team);
        }
    }

    /**
     * {@code from}: CUSTOMER, CENTRAL or SMS. {@code ai}: written by Claude (false = fixed template).
     * {@code source}: {@value #LOCAL_AGENT} when Claude on the presenter's PC wrote it (demo bridge), else null.
     */
    public record Line(Instant at, String from, String text, boolean ai, String source) {
        public static final String LOCAL_AGENT = "LOCAL_AGENT";

        public Line(Instant at, String from, String text, boolean ai) {
            this(at, from, text, ai, null);
        }
    }

    /**
     * {@code source}: AUTO (a contact from the simulator) or MANUAL (typed by the presenter).
     * {@code incidentId}: mass incident the customer belongs to, or null. {@code status}: OPEN or CLOSED (the
     * incident was normalized and the customer got a closing message). {@code firstResponseSeconds}: time the
     * central took between reading the customer's first message and answering it. {@code aiAssisted}: the
     * conversation used one of the AI slots (otherwise every text is a fixed template).
     */
    public record Conversation(
            String id,
            String source,
            Instant startedAt,
            Facts facts,
            String persona,
            List<Line> lines,
            UUID incidentId,
            String status,
            Double firstResponseSeconds,
            boolean aiAssisted) {

        public static final String OPEN = "OPEN";
        public static final String CLOSED = "CLOSED";

        public boolean open() {
            return OPEN.equals(status);
        }

        public Instant lastAt() {
            return lines.isEmpty() ? startedAt : lines.getLast().at();
        }

        Conversation withLines(List<Line> newLines) {
            return new Conversation(id, source, startedAt, facts, persona, List.copyOf(newLines), incidentId, status,
                    firstResponseSeconds, aiAssisted);
        }

        Conversation withStatus(String newStatus) {
            return new Conversation(id, source, startedAt, facts, persona, lines, incidentId, newStatus,
                    firstResponseSeconds, aiAssisted);
        }

        Conversation withIncident(UUID newIncidentId) {
            return new Conversation(id, source, startedAt, facts, persona, lines, newIncidentId, status,
                    firstResponseSeconds, aiAssisted);
        }
    }

    /** What the team told the agents (or the system recorded) about an incident, relayed to its open chats. */
    public enum UpdateKind { TEAM_UPDATE, ROOT_CAUSE_FIXED, CLOSED }

    public record Written(String text, boolean ai) {}

    /** Synthetic customer profiles, chosen from the customer id so the same customer keeps its voice. */
    public enum Persona {
        RETIREE("Aposentada", "pessoa idosa, educada, escreve com pouca pontuação e pede ajuda com calma"),
        GAMER("Gamer", "jovem impaciente que estava jogando online, usa gírias e emojis"),
        SHOP("Comércio", "dono de uma padaria preocupado porque a maquininha de cartão depende da internet"),
        REMOTE_WORKER("Home office", "profissional em home office com uma reunião por vídeo daqui a poucos minutos"),
        STUDENT("Estudante", "estudante que precisa entregar uma prova online hoje"),
        FAMILY("Família", "mãe ou pai com crianças em casa reclamando que o streaming parou");

        private final String label;
        private final String description;

        Persona(String label, String description) {
            this.label = label;
            this.description = description;
        }

        public String label() {
            return label;
        }

        public String description() {
            return description;
        }

        public static Persona of(String customerId) {
            var key = customerId == null ? "" : customerId.toUpperCase(Locale.ROOT);
            return values()[Math.floorMod(key.hashCode(), values().length)];
        }
    }
}
