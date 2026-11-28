-- =====================================================================
-- Northbridge Client Hub: constraint tests (SQLite)
-- Requirements package; no system was built. All values are synthetic.
--
-- HOW TO USE (in DB Browser for SQLite, Execute SQL tab):
-- 1. Run PART A once: select all and press Ctrl+Return. It adds 1 client, 1 contact, 1 agent.
-- 2. Run PART B one test at a time: click inside ONE statement, select it with the mouse, press Ctrl+Return.
--    Each test says EXPECTED: OK or EXPECTED: ERROR. Compare with what you see in the Message panel.
-- 3. When you finish, click "Revert Changes" (not Write Changes) so the test rows are removed.
-- =====================================================================

-- ---------------------- PART A: setup (run once) ----------------------
INSERT INTO clients (company_name, industry, address, contract_id, service_tier, contract_signed_date)
VALUES ('Sample Client Co (synthetic)', 'Retail', '1 Sample Street, Sample City', 'NCH-C-0001', 'Standard', '2026-10-01');

INSERT INTO contacts (client_id, name, email, phone, role)
VALUES (1, 'Sample Contact', 'sample.contact@sample-client.example', '+00 00000 00000', 'Primary');

INSERT INTO agents (name, email, role)
VALUES ('Sample Agent', 'sample.agent@northbridge.example', 'Service Desk Agent');

-- ---------------------- PART B: tests (one at a time) ----------------------

-- TEST 1. EXPECTED: OK (a valid ticket is accepted)
INSERT INTO tickets (reference_no, client_id, contact_id, category, priority, service, subject, description)
VALUES ('NCH-T-000001', 1, 1, 'Incident', 'High', 'Email', 'Email not syncing', 'Email does not sync on mobile.');

-- TEST 2. EXPECTED: ERROR (reference number format is wrong)
INSERT INTO tickets (reference_no, client_id, contact_id, category, priority, service, subject, description)
VALUES ('TICKET-2', 1, 1, 'Incident', 'High', 'Email', 'Bad reference', 'Test.');

-- TEST 3. EXPECTED: ERROR (priority must be Critical, High, Medium or Low)
INSERT INTO tickets (reference_no, client_id, contact_id, category, priority, service, subject, description)
VALUES ('NCH-T-000002', 1, 1, 'Incident', 'Urgent', 'Email', 'Bad priority', 'Test.');

-- TEST 4. EXPECTED: ERROR (client 99 does not exist, so the foreign key fails; needs Foreign Keys ticked in Edit Pragmas)
INSERT INTO tickets (reference_no, client_id, contact_id, category, priority, service, subject, description)
VALUES ('NCH-T-000003', 99, 1, 'Incident', 'High', 'Email', 'No such client', 'Test.');

-- TEST 5. EXPECTED: ERROR (a Resolved ticket must have a resolved_at time)
UPDATE tickets SET status = 'Resolved' WHERE reference_no = 'NCH-T-000001';

-- TEST 6. EXPECTED: OK (Resolved with a resolved_at time that is after created_at)
UPDATE tickets SET status = 'Resolved', resolved_at = datetime('now', '+1 hour') WHERE reference_no = 'NCH-T-000001';

-- TEST 7. EXPECTED: ERROR (CSAT rating must be 1 to 5)
UPDATE tickets SET csat_rating = 9 WHERE reference_no = 'NCH-T-000001';

-- TEST 8. EXPECTED: ERROR (a task cannot be Done without an owner and a completion date)
INSERT INTO onboarding_tasks (client_id, title, due_date, status)
VALUES (1, 'Upload network diagram', '2026-11-06', 'Done');

-- TEST 9. EXPECTED: OK (a task can exist without an owner until it is assigned)
INSERT INTO onboarding_tasks (client_id, title, due_date)
VALUES (1, 'Upload network diagram', '2026-11-06');

-- TEST 10. EXPECTED: ERROR (a task cannot have two owners)
INSERT INTO onboarding_tasks (client_id, title, due_date, owner_agent_id, owner_contact_id)
VALUES (1, 'Confirm working hours', '2026-11-08', 1, 1);

-- TEST 11. EXPECTED: ERROR (a client can have only one Primary contact)
INSERT INTO contacts (client_id, name, email, role)
VALUES (1, 'Second Primary', 'second.primary@sample-client.example', 'Primary');

-- TEST 12. EXPECTED: ERROR (internal notes can only be written by agents)
INSERT INTO ticket_comments (ticket_id, author_type, author_contact_id, body, is_internal)
VALUES (1, 'Client', 1, 'Internal note by a client', 1);

-- TEST 13. EXPECTED: OK (a new change request needs a reason, an impact note and a requester)
INSERT INTO change_requests (client_id, requester_type, requester_contact_id, reason, impact_note)
VALUES (1, 'Client', 1, 'Add a second service tier', 'Two more checklist tasks; no date change');

-- TEST 14. EXPECTED: ERROR (an Approved request must record who decided and when)
UPDATE change_requests SET status = 'Approved' WHERE change_request_id = 1;

-- TEST 15. EXPECTED: OK (Approved with decision-maker and date)
UPDATE change_requests SET status = 'Approved', decision_by_agent_id = 1, decision_date = '2026-11-06' WHERE change_request_id = 1;

-- Look at what you added (optional)
SELECT reference_no, status, priority, created_at, resolved_at FROM tickets;
