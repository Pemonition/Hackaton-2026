package com.pemonition.hackathon.signalx.central;

import java.time.Instant;
import java.util.List;
import java.util.Locale;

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
            Instant noticeAt) {

        public String firstName() {
            var name = customerName == null ? "" : customerName.trim();
            var space = name.indexOf(' ');
            return space > 0 ? name.substring(0, space) : name;
        }

        public boolean noticedBefore() {
            return noticeText != null;
        }
    }

    /** {@code from}: CUSTOMER, CENTRAL or SMS. {@code ai}: written by Claude (false = fixed template). */
    public record Line(Instant at, String from, String text, boolean ai) {}

    /** {@code source}: AUTO (a contact from the simulator) or MANUAL (typed by the presenter). */
    public record Conversation(
            String id,
            String source,
            Instant startedAt,
            Facts facts,
            String persona,
            List<Line> lines) {}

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
