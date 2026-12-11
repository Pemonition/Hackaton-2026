package com.pemonition.hackathon.signalx.web;

import com.pemonition.hackathon.signalx.central.CentralModel.Conversation;
import com.pemonition.hackathon.signalx.central.CentralService;
import org.springframework.boot.autoconfigure.condition.ConditionalOnExpression;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.util.List;
import java.util.Map;
import java.util.UUID;

/** Post-demo extra "Central SignalX": simulated WhatsApp-style support conversations. */
@RestController
@RequestMapping("/api/central")
@ConditionalOnExpression("${signalx.detector.enabled:false} and ${signalx.central.enabled:true}")
public class CentralController {
    private static final int MAX_TEXT = 280;
    static final int MIN_UPDATE = 3;
    static final int MAX_UPDATE = 240;
    static final int MAX_LOCAL_AGENT_TEXT = 600;
    static final int MAX_LOCAL_AGENT_CLAIM = 10;

    private final CentralService central;

    public CentralController(CentralService central) {
        this.central = central;
    }

    /** {@code incidentId} (optional): only the conversations of that incident; counters always cover all. */
    @GetMapping("/feed")
    public CentralService.Feed feed(@RequestParam(required = false) UUID incidentId) {
        return central.feed(incidentId);
    }

    /**
     * The team informs the agents. Body {@code {"text": "..."}} (3 to {@value #MAX_UPDATE} characters): recorded
     * in the incident timeline and relayed by the agents to every open conversation of the incident.
     */
    @PostMapping("/incidents/{incidentId}/updates")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public CentralService.UpdateResult update(@PathVariable UUID incidentId,
                                              @RequestBody(required = false) Map<String, String> body) {
        var text = body == null ? null : body.get("text");
        if (text == null || text.strip().length() < MIN_UPDATE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Escreva a atualização para os agentes.");
        }
        if (text.strip().length() > MAX_UPDATE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "Atualização muito longa (máximo " + MAX_UPDATE + " caracteres).");
        }
        return central.teamUpdate(incidentId, text);
    }

    /** Body {@code {"text": "..."}}; an empty text lets the customer persona write the message. */
    @PostMapping("/customers/{customerId}/messages")
    public Conversation message(@PathVariable String customerId, @RequestBody(required = false) Map<String, String> body) {
        var text = body == null ? null : body.get("text");
        if (text != null && text.length() > MAX_TEXT) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Mensagem muito longa (máximo " + MAX_TEXT + " caracteres).");
        }
        return central.manualMessage(customerId, text);
    }

    /**
     * Demo-only local agent bridge (Claude on the presenter's PC, see {@code tools/local-agent}). Claims up to
     * {@code max} conversations waiting for a personalised follow-up, each leased for a minute ({@code max=0}:
     * heartbeat only, keeps the panel's "connected" status). 404 when off.
     */
    @GetMapping("/local-agent/pending")
    public List<CentralService.LocalAgentItem> localAgentPending(@RequestParam(defaultValue = "3") int max) {
        return central.claimLocalAgent(Math.clamp(max, 0, MAX_LOCAL_AGENT_CLAIM));
    }

    /** Body {@code {"text": "..."}} (1 to {@value #MAX_LOCAL_AGENT_TEXT} characters, control characters removed). */
    @PostMapping("/local-agent/replies/{conversationId}")
    public Conversation localAgentReply(@PathVariable String conversationId,
                                        @RequestBody(required = false) Map<String, String> body) {
        var text = cleanLocalAgentText(body == null ? null : body.get("text"));
        if (text.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Escreva a resposta do agente local.");
        }
        if (text.length() > MAX_LOCAL_AGENT_TEXT) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "Resposta muito longa (máximo " + MAX_LOCAL_AGENT_TEXT + " caracteres).");
        }
        return central.localAgentReply(conversationId, text);
    }

    /** Control characters become spaces, runs of whitespace collapse, ends are trimmed. */
    public static String cleanLocalAgentText(String text) {
        if (text == null) return "";
        return text.replaceAll("\\p{Cntrl}", " ").replaceAll("\\s+", " ").strip();
    }
}
