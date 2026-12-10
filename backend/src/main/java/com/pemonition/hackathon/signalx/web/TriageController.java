package com.pemonition.hackathon.signalx.web;

import com.pemonition.hackathon.signalx.triage.TriageService;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import java.util.UUID;

/** Triage board: tickets grouped by root cause, and one action that closes a whole group. */
@RestController
@RequestMapping("/api/triage")
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class TriageController {
    private final TriageService triage;

    public TriageController(TriageService triage) {
        this.triage = triage;
    }

    @GetMapping
    public TriageService.Board board() {
        return triage.board();
    }

    @PostMapping("/groups/{incidentId}/resolve")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public TriageService.ResolveResult resolve(@PathVariable UUID incidentId) {
        return triage.resolve(incidentId);
    }
}
