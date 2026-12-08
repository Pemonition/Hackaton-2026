package com.pemonition.hackathon.auth;

import com.auth0.jwt.JWT;
import com.auth0.jwt.algorithms.Algorithm;
import com.pemonition.hackathon.user.AppUser;
import com.pemonition.hackathon.user.AppUserRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Locale;

@Service
public class AuthService {
    private final AppUserRepository users;
    private final BCryptPasswordEncoder passwordEncoder = new BCryptPasswordEncoder();
    private final Algorithm jwtAlgorithm;

    public AuthService(AppUserRepository users, @Value("${JWT_SECRET}") String jwtSecret) {
        this.users = users;
        this.jwtAlgorithm = Algorithm.HMAC256(jwtSecret.getBytes(StandardCharsets.UTF_8));
    }

    public UserResponse register(String email, String password) {
        var normalizedEmail = normalizeEmail(email);
        if (users.findByEmail(normalizedEmail).isPresent()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Email already registered.");
        }

        var user = users.save(new AppUser(normalizedEmail, passwordEncoder.encode(password)));
        return new UserResponse(user.getId().toString(), user.getEmail());
    }

    public TokenResponse login(String email, String password) {
        var user = users.findByEmail(normalizeEmail(email))
                .filter(candidate -> passwordEncoder.matches(password, candidate.getPasswordHash()))
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Invalid email or password."));
        return issueToken(user);
    }

    private TokenResponse issueToken(AppUser user) {
        var now = Instant.now();
        var expiresAt = now.plusSeconds(3600);
        var token = JWT.create()
                .withIssuer("hackathon-api")
                .withSubject(user.getId().toString())
                .withClaim("email", user.getEmail())
                .withIssuedAt(now)
                .withExpiresAt(expiresAt)
                .sign(jwtAlgorithm);
        return new TokenResponse(token, "Bearer", expiresAt.getEpochSecond());
    }

    private static String normalizeEmail(String email) {
        return email.trim().toLowerCase(Locale.ROOT);
    }

    public record UserResponse(String id, String email) {}
    public record TokenResponse(String accessToken, String tokenType, long expiresAt) {}
}
