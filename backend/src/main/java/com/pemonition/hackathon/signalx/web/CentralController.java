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
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.util.Map;

/** Post-demo extra "Central SignalX": simulated WhatsApp-style support conversations. */
@RestController
@RequestMapping("/api/central")
@ConditionalOnExpression("${signalx.detector.enabled:false} and ${signalx.central.enabled:true}")
public class CentralController {
    private static final int MAX_TEXT = 280;

    private final CentralService central;

    public CentralController(CentralService central) {
        this.central = central;
    }

    @GetMapping("/feed")
    public CentralService.Feed feed() {
        return central.feed();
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
}
