FROM debian:bookworm-slim AS flutter-build
# Empty = the panel calls the origin that serves it (same-origin). Set only to point the panel at another API.
ARG API_BASE_URL=
ARG FLUTTER_VERSION=3.50.2
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils && rm -rf /var/lib/apt/lists/*
# Retries and resume (-C -) so an unstable connection does not break the build mid-download.
RUN curl -fsSL --retry 8 --retry-all-errors --retry-delay 3 -C - "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" -o /tmp/flutter.tar.xz \
    && tar -xJf /tmp/flutter.tar.xz -C /opt \
    && rm /tmp/flutter.tar.xz
RUN git config --global --add safe.directory /opt/flutter
ENV PATH="/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:${PATH}"
WORKDIR /workspace/frontend
COPY frontend/pubspec.yaml ./
RUN flutter pub get
COPY frontend/ ./
RUN flutter build web --release --dart-define=API_BASE_URL=${API_BASE_URL}

FROM maven:3.9-eclipse-temurin-25 AS java-build
WORKDIR /workspace
COPY backend/pom.xml ./pom.xml
COPY backend/src ./src
COPY --from=flutter-build /workspace/frontend/build/web ./src/main/resources/static
COPY pitch/ ./src/main/resources/static/pitch/
COPY hub/ ./src/main/resources/static/hub/
RUN mvn -B -DskipTests package

FROM eclipse-temurin:25-jre
WORKDIR /app
COPY --from=java-build /workspace/target/hackathon-api-0.1.0-SNAPSHOT.jar /app/app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
