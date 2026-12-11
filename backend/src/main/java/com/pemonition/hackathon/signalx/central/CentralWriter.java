package com.pemonition.hackathon.signalx.central;

import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.Line;
import com.pemonition.hackathon.signalx.central.CentralModel.Persona;
import com.pemonition.hackathon.signalx.central.CentralModel.UpdateKind;
import com.pemonition.hackathon.signalx.central.CentralModel.Written;

import java.util.List;

/** Turns system facts into chat messages. Implementations never decide facts: they only write them. */
public interface CentralWriter {
    /** The customer's message, as the persona would write it, given only what the customer can perceive. */
    Written customerMessage(Persona persona, Facts facts);

    /** The support desk reply, using only {@code facts}. {@code history} holds earlier lines, oldest first. */
    Written centralReply(Facts facts, List<Line> history);

    /**
     * A new central message relaying what the team did on the customer's incident: an operator's update
     * ({@code text}), the root cause fixed, or the incident normalized (closing message). Only {@code facts} and
     * {@code text} may be used.
     */
    Written incidentUpdate(Facts facts, UpdateKind kind, String text, List<Line> history);

    /** True when messages come from Claude (otherwise fixed templates). */
    boolean ai();
}
