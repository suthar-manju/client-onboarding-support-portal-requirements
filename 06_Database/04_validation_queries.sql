-- =====================================================================
-- Northbridge Client Hub: CTE-based validation and KPI queries (SQLite)
-- ALL DATA IS SYNTHETIC. Requirements package; no system was built.
--
-- HOW TO USE (DB Browser for SQLite, Execute SQL tab):
-- 1. Run 01_schema.sql, then 03_sample_data.sql (once each).
-- 2. Open this file. Run ONE query at a time: select it with the mouse (from WITH to the semicolon) and press Ctrl+Return.
-- 3. Compare your result with the EXPECTED line above each query.
-- Queries V1 to V7 look for planned data-quality defects D1 to D6 listed in 03_sample_data.sql.
-- Query V8 and V9 are checks that should pass. V10 and V11 calculate the KPIs defined in FRD section 7.
-- Limits: times are clock hours, not working hours (K-03). K-04 is elapsed time; excluding time spent in
-- 'Waiting for client' needs a status history table, which this design does not have yet (open issue OI-7).
-- =====================================================================

-- ---------------------------------------------------------------------
-- V1. Duplicate clients (same name, different spelling or case)
-- Purpose: Finds clients that appear twice after names are trimmed and lower-cased.
-- Rule checked: Data quality: one record per client (BR-01)
-- EXPECTED: 2 row(s) (listed below)
--   3 | NCH-C-0003 | Garg, Walla and Konda | 2
--   8 | NCH-C-0008 | GARG, WALLA AND KONDA | 2
-- ---------------------------------------------------------------------
WITH normalised AS (
    SELECT client_id, contract_id, company_name,
           LOWER(TRIM(company_name)) AS name_key
    FROM clients
),
duplicate_keys AS (
    SELECT name_key, COUNT(*) AS copies
    FROM normalised
    GROUP BY name_key
    HAVING COUNT(*) > 1
)
SELECT n.client_id, n.contract_id, n.company_name, d.copies
FROM normalised AS n
JOIN duplicate_keys AS d ON d.name_key = n.name_key
ORDER BY n.name_key, n.client_id;

-- ---------------------------------------------------------------------
-- V2. Clients with no primary contact
-- Purpose: Every client needs one primary contact for onboarding reminders and ticket notices.
-- Rule checked: FR-03 (primary contact required)
-- EXPECTED: 1 row(s) (listed below)
--   12 | Gala Group | Onboarding | 2026-10-28
-- ---------------------------------------------------------------------
WITH primary_contacts AS (
    SELECT DISTINCT client_id
    FROM contacts
    WHERE role = 'Primary'
)
SELECT c.client_id, c.company_name, c.status, c.contract_signed_date
FROM clients AS c
LEFT JOIN primary_contacts AS p ON p.client_id = c.client_id
WHERE p.client_id IS NULL;

-- ---------------------------------------------------------------------
-- V3. Missing SLA policy for a client and priority
-- Purpose: Builds every expected client x priority pair and lists the pairs that have no SLA policy row.
-- Rule checked: FR-15 (SLA by client and priority), BRU-02
-- EXPECTED: 1 row(s) (listed below)
--   11 | Sami and Sons | Low | 1
-- ---------------------------------------------------------------------
WITH priorities(priority) AS (
    VALUES ('Critical'), ('High'), ('Medium'), ('Low')
),
expected AS (
    SELECT c.client_id, c.company_name, p.priority
    FROM clients AS c
    CROSS JOIN priorities AS p
    WHERE c.status <> 'Inactive'
),
gaps AS (
    SELECT e.client_id, e.company_name, e.priority
    FROM expected AS e
    LEFT JOIN sla_policies AS s
           ON s.client_id = e.client_id AND s.priority = e.priority
    WHERE s.policy_id IS NULL
)
SELECT g.client_id, g.company_name, g.priority AS missing_priority,
       (SELECT COUNT(*) FROM tickets AS t
         WHERE t.client_id = g.client_id AND t.priority = g.priority) AS tickets_without_sla_due_time
FROM gaps AS g;

-- ---------------------------------------------------------------------
-- V4. Live clients with unfinished onboarding tasks
-- Purpose: A client marked Live should have every checklist task Done.
-- Rule checked: FR-05, FR-06, BRU-04
-- EXPECTED: 1 row(s) (listed below)
--   5 | Chand-Batta | 2026-05-24 | 1 | Test access and alerts
-- ---------------------------------------------------------------------
WITH open_tasks AS (
    SELECT client_id,
           COUNT(*)            AS open_task_count,
           GROUP_CONCAT(title, '; ') AS open_task_titles
    FROM onboarding_tasks
    WHERE status <> 'Done'
    GROUP BY client_id
)
SELECT c.client_id, c.company_name, c.go_live_date, o.open_task_count, o.open_task_titles
FROM clients AS c
JOIN open_tasks AS o ON o.client_id = c.client_id
WHERE c.status = 'Live';

-- ---------------------------------------------------------------------
-- V5. Overdue onboarding tasks
-- Purpose: Tasks not Done and past their due date on the report date, with who owns the delay.
-- Rule checked: FR-08 (reminders), K-01
-- EXPECTED: 7 row(s)
-- ---------------------------------------------------------------------
WITH params AS (
    SELECT '2026-11-05' AS report_date        -- change this date to run the report for another day
),
overdue AS (
    SELECT t.client_id, t.title, t.due_date, t.status,
           CAST(julianday(p.report_date) - julianday(t.due_date) AS INTEGER) AS days_overdue,
           CASE WHEN t.owner_contact_id IS NOT NULL THEN 'Client'
                WHEN t.owner_agent_id   IS NOT NULL THEN 'Northbridge staff'
                ELSE 'No owner' END AS owner_side
    FROM onboarding_tasks AS t
    CROSS JOIN params AS p
    WHERE t.status <> 'Done' AND t.due_date < p.report_date
)
SELECT o.client_id, c.company_name, o.title, o.due_date, o.status, o.days_overdue, o.owner_side
FROM overdue AS o
JOIN clients AS c ON c.client_id = o.client_id
ORDER BY o.days_overdue DESC, o.client_id;

-- ---------------------------------------------------------------------
-- V6. SLA result summary
-- Purpose: Counts tickets that met the resolution SLA, were resolved late, or are still open and past due.
-- Rule checked: FR-16, K-05
-- EXPECTED: 4 row(s) (listed below)
--   Resolved within SLA | 109 | 78.4
--   Open and past due | 17 | 12.2
--   Resolved late | 10 | 7.2
--   Open, still within SLA | 3 | 2.2
-- ---------------------------------------------------------------------
WITH params AS (
    SELECT '2026-11-05 09:00:00' AS report_time
),
checked AS (
    SELECT t.ticket_id,
           CASE
               WHEN t.resolved_at IS NOT NULL AND t.resolved_at >  t.sla_resolution_due_at THEN 'Resolved late'
               WHEN t.resolved_at IS NOT NULL                                              THEN 'Resolved within SLA'
               WHEN p.report_time > t.sla_resolution_due_at                                THEN 'Open and past due'
               ELSE 'Open, still within SLA'
           END AS sla_result
    FROM tickets AS t
    CROSS JOIN params AS p
    WHERE t.sla_resolution_due_at IS NOT NULL
)
SELECT sla_result, COUNT(*) AS tickets,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM checked), 1) AS share_pct
FROM checked
GROUP BY sla_result
ORDER BY tickets DESC;

-- ---------------------------------------------------------------------
-- V7. Open tickets with no first response
-- Purpose: Tickets past the New status that have no first response time recorded, oldest first.
-- Rule checked: FR-15 (response timer), K-03
-- EXPECTED: 4 row(s) (listed below)
--   NCH-T-000054 | 4 | Medium | In progress | 2026-08-07 14:19:00 | 89.8
--   NCH-T-000101 | 9 | Medium | In progress | 2026-10-01 11:02:00 | 34.9
--   NCH-T-000118 | 9 | High | In progress | 2026-10-20 10:38:00 | 15.9
--   NCH-T-000131 | 3 | Medium | In progress | 2026-10-30 09:50:00 | 6.0
-- ---------------------------------------------------------------------
WITH params AS (
    SELECT '2026-11-05 09:00:00' AS report_time
)
SELECT t.reference_no, t.client_id, t.priority, t.status, t.created_at,
       ROUND(julianday(p.report_time) - julianday(t.created_at), 1) AS age_days
FROM tickets AS t
CROSS JOIN params AS p
WHERE t.status <> 'New' AND t.first_response_at IS NULL
ORDER BY age_days DESC;

-- ---------------------------------------------------------------------
-- V8. Cross-table checks the database cannot enforce on its own
-- Purpose: Checks that a ticket's contact, a task's client owner and a comment's client author all belong to the same client company. Each row below should show 0 problems.
-- Rule checked: BRU-03 (company-level data separation)
-- EXPECTED: 3 row(s) (listed below)
--   Ticket contact belongs to ticket client | 0 | PASS
--   Task client owner belongs to task client | 0 | PASS
--   Comment client author belongs to ticket client | 0 | PASS
-- ---------------------------------------------------------------------
WITH ticket_check AS (
    SELECT COUNT(*) AS problems
    FROM tickets AS t
    JOIN contacts AS c ON c.contact_id = t.contact_id
    WHERE c.client_id <> t.client_id
),
task_check AS (
    SELECT COUNT(*) AS problems
    FROM onboarding_tasks AS o
    JOIN contacts AS c ON c.contact_id = o.owner_contact_id
    WHERE c.client_id <> o.client_id
),
comment_check AS (
    SELECT COUNT(*) AS problems
    FROM ticket_comments AS m
    JOIN tickets  AS t ON t.ticket_id  = m.ticket_id
    JOIN contacts AS c ON c.contact_id = m.author_contact_id
    WHERE c.client_id <> t.client_id
)
SELECT 'Ticket contact belongs to ticket client' AS check_name, problems,
       CASE WHEN problems = 0 THEN 'PASS' ELSE 'FAIL' END AS result FROM ticket_check
UNION ALL
SELECT 'Task client owner belongs to task client', problems,
       CASE WHEN problems = 0 THEN 'PASS' ELSE 'FAIL' END FROM task_check
UNION ALL
SELECT 'Comment client author belongs to ticket client', problems,
       CASE WHEN problems = 0 THEN 'PASS' ELSE 'FAIL' END FROM comment_check;

-- ---------------------------------------------------------------------
-- V9. Control totals
-- Purpose: Reconciles counts so nothing was lost or double counted when the data was loaded.
-- Rule checked: Load control
-- EXPECTED: 3 row(s) (listed below)
--   Status counts add up to ticket rows | 140 | 140 | PASS
--   Client counts add up to ticket rows | 140 | 140 | PASS
--   Every ticket has a unique reference number | 140 | 140 | PASS
-- ---------------------------------------------------------------------
WITH by_status AS (
    SELECT status, COUNT(*) AS n FROM tickets GROUP BY status
),
by_client AS (
    SELECT client_id, COUNT(*) AS n FROM tickets GROUP BY client_id
),
totals AS (
    SELECT (SELECT COUNT(*) FROM tickets)           AS ticket_rows,
           (SELECT SUM(n) FROM by_status)           AS sum_by_status,
           (SELECT SUM(n) FROM by_client)           AS sum_by_client,
           (SELECT COUNT(DISTINCT reference_no) FROM tickets) AS distinct_references
)
SELECT 'Status counts add up to ticket rows' AS check_name, ticket_rows AS expected, sum_by_status AS actual,
       CASE WHEN ticket_rows = sum_by_status THEN 'PASS' ELSE 'FAIL' END AS result FROM totals
UNION ALL
SELECT 'Client counts add up to ticket rows', ticket_rows, sum_by_client,
       CASE WHEN ticket_rows = sum_by_client THEN 'PASS' ELSE 'FAIL' END FROM totals
UNION ALL
SELECT 'Every ticket has a unique reference number', ticket_rows, distinct_references,
       CASE WHEN ticket_rows = distinct_references THEN 'PASS' ELSE 'FAIL' END FROM totals;

-- ---------------------------------------------------------------------
-- V10. Support KPIs by month (K-03 to K-08)
-- Purpose: Monthly KPI table for the reporting module, using the formulas in FRD section 7.
-- Rule checked: FR-17, FR-18, K-03 to K-08
-- EXPECTED: 9 row(s)
-- ---------------------------------------------------------------------
WITH t AS (
    SELECT substr(created_at, 1, 7) AS month,
           status, created_via, csat_rating,
           (julianday(first_response_at) - julianday(created_at)) * 24 AS first_response_hours,
           (julianday(resolved_at)       - julianday(created_at)) * 24 AS resolution_hours,
           CASE WHEN resolved_at IS NOT NULL AND sla_resolution_due_at IS NOT NULL
                THEN CASE WHEN resolved_at <= sla_resolution_due_at THEN 1 ELSE 0 END END AS met_sla
    FROM tickets
)
SELECT month,
       COUNT(*)                                                   AS tickets,
       ROUND(AVG(first_response_hours), 1)                        AS k03_avg_first_response_h,
       ROUND(AVG(resolution_hours), 1)                            AS k04_avg_resolution_h,
       ROUND(100.0 * SUM(met_sla) / COUNT(met_sla), 1)            AS k05_sla_compliance_pct,
       SUM(CASE WHEN status NOT IN ('Resolved', 'Closed') THEN 1 ELSE 0 END) AS k06_still_open,
       ROUND(100.0 * SUM(created_via = 'Portal') / COUNT(*), 1)   AS k07_portal_share_pct,
       ROUND(AVG(csat_rating), 2)                                 AS k08_avg_csat
FROM t
GROUP BY month
ORDER BY month;

-- ---------------------------------------------------------------------
-- V11. Onboarding KPIs (K-01 and K-02)
-- Purpose: Average onboarding cycle time for Live clients and the share of clients whose tasks come from the standard checklist.
-- Rule checked: FR-17, K-01, K-02
-- EXPECTED: 1 row(s) (listed below)
--   9 | 37.8 | 26.0 | 51.0 | 100.0
-- ---------------------------------------------------------------------
WITH live AS (
    SELECT client_id, julianday(go_live_date) - julianday(contract_signed_date) AS cycle_days
    FROM clients
    WHERE status = 'Live' AND go_live_date IS NOT NULL
),
with_template AS (
    SELECT client_id, MIN(CASE WHEN template_id IS NOT NULL THEN 1 ELSE 0 END) AS uses_checklist
    FROM onboarding_tasks
    GROUP BY client_id
)
SELECT (SELECT COUNT(*) FROM live)                          AS live_clients,
       (SELECT ROUND(AVG(cycle_days), 1) FROM live)         AS k01_avg_cycle_days,
       (SELECT MIN(cycle_days) FROM live)                   AS k01_min_days,
       (SELECT MAX(cycle_days) FROM live)                   AS k01_max_days,
       (SELECT ROUND(100.0 * SUM(uses_checklist) / COUNT(*), 1) FROM with_template) AS k02_checklist_adherence_pct;
