-- =====================================================================
-- Northbridge Client Hub: database schema (SQLite)
-- Requirements package; no system was built. Fictional firm, synthetic data only.
-- Author: Manju Suthar | Version 1.1 | Source: FRD NCH-FRD-001 sections 6.1 and 6.4
-- v1.1: added the five intake-form columns to clients so every field in FRD 6.1 has a home.
--
-- Run this whole file once in DB Browser for SQLite (Execute SQL tab).
-- It is safe to run again: the DROP statements remove the old tables first.
-- Dates are stored as text: YYYY-MM-DD. Date and time as text: YYYY-MM-DD HH:MM:SS.
-- =====================================================================

DROP TABLE IF EXISTS change_requests;
DROP TABLE IF EXISTS ticket_comments;
DROP TABLE IF EXISTS tickets;
DROP TABLE IF EXISTS onboarding_tasks;
DROP TABLE IF EXISTS sla_policies;
DROP TABLE IF EXISTS contacts;
DROP TABLE IF EXISTS agents;
DROP TABLE IF EXISTS clients;

-- ---------------------------------------------------------------------
-- 1. clients: one row per client company (FR-01, BR-01)
-- Clients are never deleted. Use status = 'Inactive' instead.
-- ---------------------------------------------------------------------
CREATE TABLE clients (
    client_id             INTEGER PRIMARY KEY AUTOINCREMENT,
    company_name          TEXT    NOT NULL,
    industry              TEXT    NOT NULL,
    address               TEXT    NOT NULL,
    contract_id           TEXT    NOT NULL UNIQUE
                          CHECK (contract_id GLOB 'NCH-C-[0-9][0-9][0-9][0-9]'),
    service_tier          TEXT    NOT NULL
                          CHECK (service_tier IN ('Basic', 'Standard', 'Premium')),
    contract_signed_date  TEXT    NOT NULL
                          CHECK (date(contract_signed_date) = contract_signed_date),
    go_live_date          TEXT
                          CHECK (go_live_date IS NULL OR date(go_live_date) = go_live_date),
    status                TEXT    NOT NULL DEFAULT 'Onboarding'
                          CHECK (status IN ('Onboarding', 'Live', 'Inactive')),
    -- Intake form answers (FRD 6.1). Empty until the client submits the intake form; required at submission by the application.
    users_to_support        INTEGER CHECK (users_to_support IS NULL OR users_to_support > 0),
    required_services       TEXT,   -- comma-separated list from the services list (kept simple; a link table would be the strict design)
    preferred_go_live_date  TEXT    CHECK (preferred_go_live_date IS NULL OR date(preferred_go_live_date) = preferred_go_live_date),
    working_hours           TEXT,   -- working hours and time zone from a list
    existing_tools          TEXT    CHECK (existing_tools IS NULL OR length(existing_tools) <= 500),
    created_at            TEXT    NOT NULL DEFAULT (datetime('now')),
    CHECK (go_live_date IS NULL OR go_live_date >= contract_signed_date)
);

-- ---------------------------------------------------------------------
-- 2. contacts: people at the client company (FR-03, FR-21)
-- ---------------------------------------------------------------------
CREATE TABLE contacts (
    contact_id  INTEGER PRIMARY KEY AUTOINCREMENT,
    client_id   INTEGER NOT NULL REFERENCES clients (client_id) ON DELETE CASCADE,
    name        TEXT    NOT NULL,
    email       TEXT    NOT NULL CHECK (email LIKE '%_@_%._%'),
    phone       TEXT,
    role        TEXT    NOT NULL DEFAULT 'Secondary'
                CHECK (role IN ('Primary', 'Secondary')),
    UNIQUE (client_id, email)
);
-- Only one Primary contact per client
CREATE UNIQUE INDEX ux_contacts_one_primary ON contacts (client_id) WHERE role = 'Primary';

-- ---------------------------------------------------------------------
-- 3. agents: Northbridge staff who use the portal (FR-21)
-- ---------------------------------------------------------------------
CREATE TABLE agents (
    agent_id   INTEGER PRIMARY KEY AUTOINCREMENT,
    name       TEXT    NOT NULL,
    email      TEXT    NOT NULL UNIQUE CHECK (email LIKE '%_@_%._%'),
    role       TEXT    NOT NULL
               CHECK (role IN ('Service Desk Agent', 'Service Desk Team Lead',
                               'Delivery Manager', 'Account Manager', 'Administrator')),
    is_active  INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1))
);

-- ---------------------------------------------------------------------
-- 4. sla_policies: response and resolution times by client and priority (FR-15, BRU-02)
-- Times are set per contract, so they are data and not fixed in the code.
-- ---------------------------------------------------------------------
CREATE TABLE sla_policies (
    policy_id           INTEGER PRIMARY KEY AUTOINCREMENT,
    client_id           INTEGER NOT NULL REFERENCES clients (client_id),
    priority            TEXT    NOT NULL
                        CHECK (priority IN ('Critical', 'High', 'Medium', 'Low')),
    response_minutes    INTEGER NOT NULL CHECK (response_minutes > 0),
    resolution_minutes  INTEGER NOT NULL CHECK (resolution_minutes > 0),
    UNIQUE (client_id, priority),
    CHECK (resolution_minutes >= response_minutes)
);

-- ---------------------------------------------------------------------
-- 5. onboarding_tasks: checklist tasks for each client (FR-05, FR-06, BRU-04)
-- The owner is either a staff member (owner_agent_id) or a client contact (owner_contact_id).
-- A task may have no owner until it is assigned, but never two owners.
-- A task can be Done only with an owner and a completion date.
-- template_id points to a checklist template kept in configuration (no template table in this release).
-- ---------------------------------------------------------------------
CREATE TABLE onboarding_tasks (
    task_id           INTEGER PRIMARY KEY AUTOINCREMENT,
    client_id         INTEGER NOT NULL REFERENCES clients (client_id) ON DELETE CASCADE,
    template_id       INTEGER,
    title             TEXT    NOT NULL,
    owner_agent_id    INTEGER REFERENCES agents (agent_id),
    owner_contact_id  INTEGER REFERENCES contacts (contact_id),
    due_date          TEXT    NOT NULL CHECK (date(due_date) = due_date),
    status            TEXT    NOT NULL DEFAULT 'Not started'
                      CHECK (status IN ('Not started', 'In progress', 'Blocked', 'Done')),
    completed_at      TEXT,
    created_at        TEXT    NOT NULL DEFAULT (datetime('now')),
    CHECK (NOT (owner_agent_id IS NOT NULL AND owner_contact_id IS NOT NULL)),
    CHECK (status <> 'Done' OR
           ((owner_agent_id IS NOT NULL OR owner_contact_id IS NOT NULL) AND completed_at IS NOT NULL)),
    CHECK (status = 'Done' OR completed_at IS NULL)
);

-- ---------------------------------------------------------------------
-- 6. tickets: support requests (FR-10 to FR-16, BRU-01)
-- ---------------------------------------------------------------------
CREATE TABLE tickets (
    ticket_id              INTEGER PRIMARY KEY AUTOINCREMENT,
    reference_no           TEXT    NOT NULL UNIQUE
                           CHECK (reference_no GLOB 'NCH-T-[0-9][0-9][0-9][0-9][0-9][0-9]'),
    client_id              INTEGER NOT NULL REFERENCES clients (client_id),
    contact_id             INTEGER NOT NULL REFERENCES contacts (contact_id),
    category               TEXT    NOT NULL
                           CHECK (category IN ('Incident', 'Service request', 'Access request', 'Question')),
    priority               TEXT    NOT NULL
                           CHECK (priority IN ('Critical', 'High', 'Medium', 'Low')),
    service                TEXT    NOT NULL,
    subject                TEXT    NOT NULL CHECK (length(subject) <= 120),
    description            TEXT    NOT NULL CHECK (length(description) <= 2000),
    status                 TEXT    NOT NULL DEFAULT 'New'
                           CHECK (status IN ('New', 'In progress', 'Waiting for client', 'Resolved', 'Closed')),
    created_via            TEXT    NOT NULL DEFAULT 'Portal'
                           CHECK (created_via IN ('Portal', 'Email', 'Phone')),
    created_at             TEXT    NOT NULL DEFAULT (datetime('now')),
    first_response_at      TEXT,
    resolved_at            TEXT,
    sla_resolution_due_at  TEXT,
    csat_rating            INTEGER CHECK (csat_rating IS NULL OR csat_rating BETWEEN 1 AND 5),
    assigned_agent_id      INTEGER REFERENCES agents (agent_id),
    CHECK (first_response_at IS NULL OR first_response_at >= created_at),
    CHECK (resolved_at IS NULL OR resolved_at >= created_at),
    CHECK (status NOT IN ('Resolved', 'Closed') OR resolved_at IS NOT NULL),
    CHECK (csat_rating IS NULL OR status IN ('Resolved', 'Closed'))
);

-- ---------------------------------------------------------------------
-- 7. ticket_comments: conversation and internal notes on a ticket (FR-13)
-- A comment is written by a client contact or by an agent, never both.
-- Internal notes (is_internal = 1) can only be written by agents and are not shown to clients.
-- ---------------------------------------------------------------------
CREATE TABLE ticket_comments (
    comment_id         INTEGER PRIMARY KEY AUTOINCREMENT,
    ticket_id          INTEGER NOT NULL REFERENCES tickets (ticket_id) ON DELETE CASCADE,
    author_type        TEXT    NOT NULL CHECK (author_type IN ('Client', 'Agent')),
    author_contact_id  INTEGER REFERENCES contacts (contact_id),
    author_agent_id    INTEGER REFERENCES agents (agent_id),
    body               TEXT    NOT NULL,
    is_internal        INTEGER NOT NULL DEFAULT 0 CHECK (is_internal IN (0, 1)),
    created_at         TEXT    NOT NULL DEFAULT (datetime('now')),
    CHECK ((author_type = 'Client' AND author_contact_id IS NOT NULL AND author_agent_id IS NULL) OR
           (author_type = 'Agent'  AND author_agent_id IS NOT NULL AND author_contact_id IS NULL)),
    CHECK (is_internal = 0 OR author_type = 'Agent')
);

-- ---------------------------------------------------------------------
-- 8. change_requests: scope changes raised during onboarding (FR-23, BR-13, BRU-05)
-- Needs a reason and an impact note. The status Submitted or Under review has no decision yet;
-- Approved, Rejected or Implemented must record who decided and when.
-- The requester is a client contact or a staff member, never both.
-- ---------------------------------------------------------------------
CREATE TABLE change_requests (
    change_request_id     INTEGER PRIMARY KEY AUTOINCREMENT,
    client_id             INTEGER NOT NULL REFERENCES clients (client_id),
    requester_type        TEXT    NOT NULL CHECK (requester_type IN ('Client', 'Staff')),
    requester_contact_id  INTEGER REFERENCES contacts (contact_id),
    requester_agent_id    INTEGER REFERENCES agents (agent_id),
    reason                TEXT    NOT NULL,
    impact_note           TEXT    NOT NULL,
    status                TEXT    NOT NULL DEFAULT 'Submitted'
                          CHECK (status IN ('Submitted', 'Under review', 'Approved', 'Rejected', 'Implemented')),
    decision_by_agent_id  INTEGER REFERENCES agents (agent_id),
    decision_date         TEXT    CHECK (decision_date IS NULL OR date(decision_date) = decision_date),
    created_at            TEXT    NOT NULL DEFAULT (datetime('now')),
    CHECK ((requester_type = 'Client' AND requester_contact_id IS NOT NULL AND requester_agent_id IS NULL) OR
           (requester_type = 'Staff'  AND requester_agent_id IS NOT NULL AND requester_contact_id IS NULL)),
    CHECK ((status IN ('Submitted', 'Under review') AND decision_by_agent_id IS NULL AND decision_date IS NULL) OR
           (status IN ('Approved', 'Rejected', 'Implemented') AND decision_by_agent_id IS NOT NULL AND decision_date IS NOT NULL))
);

-- ---------------------------------------------------------------------
-- Indexes for the searches and KPI reports in the FRD
-- ---------------------------------------------------------------------
CREATE INDEX ix_contacts_client      ON contacts (client_id);
CREATE INDEX ix_tasks_client_status  ON onboarding_tasks (client_id, status);
CREATE INDEX ix_tasks_due_date       ON onboarding_tasks (due_date);
CREATE INDEX ix_tickets_client_status ON tickets (client_id, status);
CREATE INDEX ix_tickets_created_at   ON tickets (created_at);
CREATE INDEX ix_tickets_agent        ON tickets (assigned_agent_id);
CREATE INDEX ix_comments_ticket      ON ticket_comments (ticket_id);
CREATE INDEX ix_cr_client_status     ON change_requests (client_id, status);

-- Check: should list 8 tables (plus sqlite_sequence)
SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name;
