# Deployment path

## Current target

- GitHub repository: `Pemonition/Hackaton-2026` (private).
- Render: web service built from the root `Dockerfile`. It must track `main` with auto-deploy enabled for the shared production preview.
- Neon: PostgreSQL project `hackathon-2026` in AWS US East (N. Virginia), matching Render's Virginia region.
- Public preview and API URL: `https://hackathon-2026-api.onrender.com`.

`DB_CONNECTION_STRING` holds Neon's PostgreSQL URL. The Java API converts it to a JDBC URL, removes Neon's pooler hostname for Flyway migrations, and requires TLS. Flyway baselines a non-empty schema at version 0 so the starter's version 1 migration can create its own table while leaving legacy tables untouched. Keep this connection pointed only at the intended application database. `JWT_SECRET` is a random secret of at least 32 bytes. Keep both values in Render's secret environment settings; never commit or print them. Spring binds to Render's `PORT` on `0.0.0.0`.

Render currently uses its default TCP port health probe. The API also exposes `GET /health/live` and `GET /health/ready`; the latter checks database readiness and can be selected as an HTTP health path from Render service settings.

## Real queue on Render (CloudAMQP)

By default Render runs one process with an in-memory queue (`SIGNALX_QUEUE=memory`). To send the events through a
real RabbitMQ without paying for extra services, use a free CloudAMQP instance (plan "Little Lemur") in a US-East
region and add these to Render's environment (values from the CloudAMQP instance page, never committed):

| Variable | Value |
|---|---|
| `SIGNALX_QUEUE` | `rabbitmq` |
| `RABBITMQ_HOST` | the instance host (e.g. `xxx.rmq.cloudamqp.com`) |
| `RABBITMQ_PORT` | `5671` |
| `RABBITMQ_SSL` | `true` |
| `RABBITMQ_USERNAME` / `RABBITMQ_VHOST` | the instance user (it is also the vhost) |
| `RABBITMQ_PASSWORD` | the instance password (secret) |

The simulator and detector still share one Render process (both flags stay `true`), but every event goes
simulator → RabbitMQ → detector, and the CloudAMQP console shows the queue traffic. Remove `SIGNALX_QUEUE` to go back.

## GitHub flow

GitHub Actions runs a Maven package build, Flutter analysis and web build, and a production Docker build on pushes and pull requests. The shared workflow is pull requests into `main`; the verified Render service tracks `main` with auto-deploy enabled.

The Flutter site and API are packaged into one Java service, so production uses same-origin requests and does not need a production CORS allowlist. `API_BASE_URL` is empty by default in the Dockerfile and Compose, so the panel calls the origin that served it: the same image works on localhost, from another device on the LAN (`http://<machine-ip>:8080`) and on Render. Set it only when the panel must call a different API (for example `flutter run` against a local API).

## Local run

`docker compose up --build` builds the Flutter web app and API together and starts a local PostgreSQL database. Open `http://localhost:8080`. Schema migrations run on API startup. Use `.env.example` only for local development defaults; production secrets belong in Render's environment settings.

## Operational decisions still open

- Whether free-tier cold starts and quotas are acceptable for the judging schedule.
- Whether to use a custom domain or keep the Render URL.
- Email delivery, confirmation, and account recovery.
- Token revocation and authorization roles.
- Database backup/retention and data reset strategy for the demo.
- Whether automatic migrations at startup remain appropriate once multiple API instances or team deploys are involved.
