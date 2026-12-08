package com.pemonition.hackathon.config;

import com.zaxxer.hikari.HikariConfig;
import com.zaxxer.hikari.HikariDataSource;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import javax.sql.DataSource;
import java.net.URI;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;

@Configuration
public class DataSourceConfig {
    @Bean
    DataSource dataSource(
            @Value("${DB_CONNECTION_STRING}") String configuredConnection,
            @Value("${DB_USERNAME:}") String configuredUsername,
            @Value("${DB_PASSWORD:}") String configuredPassword) {
        var config = new HikariConfig();

        if (configuredConnection.startsWith("jdbc:postgresql:")) {
            config.setJdbcUrl(configuredConnection);
            if (!configuredUsername.isBlank()) config.setUsername(configuredUsername);
            if (!configuredPassword.isBlank()) config.setPassword(configuredPassword);
        } else {
            configureFromPostgresUrl(config, configuredConnection);
        }

        config.setMaximumPoolSize(5);
        config.setMinimumIdle(0);
        config.setPoolName("hackathon-api-pool");
        return new HikariDataSource(config);
    }

    private static void configureFromPostgresUrl(HikariConfig config, String value) {
        final URI uri;
        try {
            uri = URI.create(value);
        } catch (IllegalArgumentException exception) {
            throw new IllegalStateException("DB_CONNECTION_STRING must be a JDBC or PostgreSQL URL.");
        }

        if (!"postgresql".equals(uri.getScheme()) && !"postgres".equals(uri.getScheme())) {
            throw new IllegalStateException("DB_CONNECTION_STRING must be a JDBC or PostgreSQL URL.");
        }

        var rawUserInfo = uri.getRawUserInfo();
        var separator = rawUserInfo == null ? -1 : rawUserInfo.indexOf(':');
        var database = uri.getRawPath();
        if (separator < 1 || separator == rawUserInfo.length() - 1 || database == null || database.length() < 2) {
            throw new IllegalStateException("DB_CONNECTION_STRING is missing database credentials or database name.");
        }

        var username = decodeUrlComponent(rawUserInfo.substring(0, separator));
        var password = decodeUrlComponent(rawUserInfo.substring(separator + 1));
        var databaseName = decodeUrlComponent(database.substring(1));
        var host = uri.getHost().replace("-pooler", "");
        var port = uri.getPort() < 0 ? 5432 : uri.getPort();

        config.setJdbcUrl("jdbc:postgresql://%s:%d/%s?sslmode=require".formatted(host, port, databaseName));
        config.setUsername(username);
        config.setPassword(password);
    }

    private static String decodeUrlComponent(String value) {
        return URLDecoder.decode(value.replace("+", "%2B"), StandardCharsets.UTF_8);
    }
}
