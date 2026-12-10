package com.pemonition.hackathon.auth;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;

/**
 * Creates the shared demo account for the jury when SIGNALX_DEMO_EMAIL and SIGNALX_DEMO_PASSWORD are set.
 * The password lives only in the local .env or the host's secret store, never in the repository; the user is
 * stored like any other (BCrypt hash). Without both variables nothing happens.
 */
@Component
public class DemoUserSeeder {
    private static final Logger log = LoggerFactory.getLogger(DemoUserSeeder.class);

    private final AuthService auth;
    private final String email;
    private final String password;

    public DemoUserSeeder(AuthService auth,
                          @Value("${signalx.demo.email:}") String email,
                          @Value("${signalx.demo.password:}") String password) {
        this.auth = auth;
        this.email = email;
        this.password = password;
    }

    @EventListener(ApplicationReadyEvent.class)
    public void seed() {
        if (email.isBlank() || password.isBlank()) return;
        if (password.length() < 12) {
            log.warn("SIGNALX_DEMO_PASSWORD must have at least 12 characters; demo account not created");
            return;
        }
        try {
            auth.register(email, password);
            log.info("Demo account {} created", email);
        } catch (ResponseStatusException alreadyThere) {
            log.info("Demo account {} already exists", email);
        } catch (RuntimeException raced) {
            // api and simulator share the database and may both try at startup; one insert wins.
            log.info("Demo account {} not created here ({})", email, raced.getMessage());
        }
    }
}
