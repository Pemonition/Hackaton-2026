-- SignalX incident management. Customer and topology data are synthetic and rebuilt from the seed.

CREATE SEQUENCE incident_code_seq START 1;

CREATE TABLE incidents (
    id UUID PRIMARY KEY,
    code VARCHAR(16) NOT NULL UNIQUE,
    status VARCHAR(16) NOT NULL CHECK (status IN ('ACTIVE', 'RESOLVED', 'MERGED')),
    probable_cause VARCHAR(32) NOT NULL,
    root_node_id VARCHAR(40) NOT NULL,
    root_node_type VARCHAR(8) NOT NULL,
    root_node_name VARCHAR(80) NOT NULL,
    area_names VARCHAR(400) NOT NULL,
    affected_count INT NOT NULL DEFAULT 0,
    first_event_at TIMESTAMPTZ NOT NULL,
    opened_at TIMESTAMPTZ NOT NULL,
    resolved_at TIMESTAMPTZ,
    merged_into UUID REFERENCES incidents (id)
);

-- One open incident per failure location.
CREATE UNIQUE INDEX incidents_one_active_per_node ON incidents (root_node_id) WHERE status = 'ACTIVE';
CREATE INDEX incidents_status_opened ON incidents (status, opened_at DESC);

-- A customer is linked to an incident at most once.
CREATE TABLE incident_customers (
    incident_id UUID NOT NULL REFERENCES incidents (id),
    customer_id VARCHAR(16) NOT NULL,
    down_reason VARCHAR(16) NOT NULL,
    linked_at TIMESTAMPTZ NOT NULL,
    notified_at TIMESTAMPTZ,
    restored_at TIMESTAMPTZ,
    PRIMARY KEY (incident_id, customer_id)
);
CREATE INDEX incident_customers_customer ON incident_customers (customer_id);

CREATE TABLE incident_timeline (
    id BIGSERIAL PRIMARY KEY,
    incident_id UUID NOT NULL REFERENCES incidents (id),
    at TIMESTAMPTZ NOT NULL,
    type VARCHAR(24) NOT NULL,
    message VARCHAR(500) NOT NULL
);
CREATE INDEX incident_timeline_incident ON incident_timeline (incident_id, at);

-- Simulated customer notices (no real SMS/WhatsApp is sent).
CREATE TABLE customer_notifications (
    id BIGSERIAL PRIMARY KEY,
    incident_id UUID NOT NULL REFERENCES incidents (id),
    customer_id VARCHAR(16) NOT NULL,
    kind VARCHAR(16) NOT NULL CHECK (kind IN ('START', 'RESOLVED')),
    channel VARCHAR(24) NOT NULL,
    message VARCHAR(500) NOT NULL,
    sent_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX customer_notifications_customer ON customer_notifications (customer_id, sent_at DESC);
CREATE INDEX customer_notifications_incident ON customer_notifications (incident_id);

-- Customer contacts with support; the event id makes consumption idempotent.
CREATE TABLE customer_contacts (
    event_id VARCHAR(40) PRIMARY KEY,
    customer_id VARCHAR(16) NOT NULL,
    occurred_at TIMESTAMPTZ NOT NULL,
    received_at TIMESTAMPTZ NOT NULL,
    incident_id UUID REFERENCES incidents (id),
    outcome VARCHAR(24) NOT NULL
);
CREATE INDEX customer_contacts_customer ON customer_contacts (customer_id);

-- Ground truth published by the simulator; used only to compute demo metrics.
CREATE TABLE scenario_faults (
    fault_id VARCHAR(40) PRIMARY KEY,
    cause VARCHAR(32) NOT NULL,
    node_id VARCHAR(40) NOT NULL,
    origin VARCHAR(16) NOT NULL,
    started_at TIMESTAMPTZ NOT NULL,
    ended_at TIMESTAMPTZ,
    affected_customers INT NOT NULL
);
