# Client Onboarding and Support Portal: Requirements Package

**Requirements package; no system was built.**
Northbridge IT Services, its people, clients and all data are fictional or synthetic. Stakeholder input was simulated from desk research, not taken from real interviews.

## What this project is

A business analysis package for a fictional IT services firm that wants a portal where new clients onboard and raise support requests. It covers the work a Business Analyst does before development starts: requirements, process maps, user stories, wireframes, data design, API design, validation queries and UAT test design.

## At a glance

| Item | Count |
|---|---|
| Business requirements (MoSCoW) | 19 (10 Must, 5 Should, 2 Could, 2 Won't) |
| Functional requirements | 23 (FR-01 to FR-23) |
| User stories with Given/When/Then criteria | 15 (51 acceptance criteria) |
| KPIs defined | 8 (K-01 to K-08) |
| Wireframe screens | 6 |
| Database tables | 8 (SQLite) |
| API endpoints | 6 (OpenAPI 3.0.3, Postman mock) |
| SQL validation queries | 11 (CTE-based) |
| UAT test cases designed | 59 (none executed) |
| Change requests logged | 10 (2 are invented sample scenarios) |

## Walkthrough

Start with `09_Presentation/NCH_Project_Walkthrough.pptx` (12 slides).

## Repository structure

| Folder | What it holds |
|---|---|
| `01_Research_and_Elicitation` | Desk research summary, elicitation pack (simulated sessions), pain points and problem statement |
| `02_Requirements` | Requirements workbook (stakeholders, MoSCoW, risk log), BRD, FRD, user stories, sprint plan and KPI definitions |
| `03_Process_Maps` | BPMN process maps (draw.io) and process descriptions with gap analysis |
| `04_Jira_Confluence` | Jira import file, Confluence page text and screenshots |
| `05_Wireframes` | Six wireframe screens (PNG, SVG) and the wireframe specification |
| `06_Database` | Schema, constraint tests, sample data, validation queries, ERD, data dictionary and screenshots |
| `07_API` | OpenAPI file, Python notebook, Postman and notebook screenshots |
| `08_UAT_and_Traceability` | UAT test cases, traceability matrix, change request log and defect log template |
| `09_Presentation` | PowerPoint walkthrough |

## Traceability

Every business requirement is traced to its functional requirements, user stories, wireframe screens, API endpoints, database tables, KPIs and test cases in `08_UAT_and_Traceability/NCH_UAT_Traceability_ChangeLog.xlsx`. 15 of 19 requirements have stories and tests. BR-12, BR-17, BR-18 and BR-19 (Could and Won't) have no story in this release.

## How to run the SQL files (DB Browser for SQLite)

1. Create a new database.
2. Run `06_Database/01_schema.sql`, then `03_sample_data.sql`, and write the changes.
3. Run the queries in `04_validation_queries.sql` one at a time and compare each result with the `EXPECTED` line above it.

The sample data contains six planted defects (D1 to D6) so the queries have something to find. They are not real findings.

## Limits

- Stakeholder sessions were simulated from desk research.
- Story points are sample estimates; non-functional targets are proposed values.
- The Postman mock server returns fixed example responses only. It stores nothing and checks no rules.
- KPI figures calculated from the synthetic data are not results.
- Times in the SQL queries are clock hours, not working hours. K-04 includes time in "Waiting for client" because the design has no status history table (open issue OI-7).
- 59 UAT test cases are designed from the acceptance criteria. None was executed because no system exists.
- Open design issues OI-7 to OI-11 (status history, audit log, documents, logs, handover fields) are recorded in the change request log.

## Links

- Confluence space: ADD YOUR LINK HERE
- Jira board: ADD YOUR LINK HERE
- Clickable wireframe prototype: ADD YOUR LINK HERE

## Tools used

Jira, Confluence, draw.io, Figma, SQLite (DB Browser), OpenAPI/Swagger Editor, Postman, Python (Faker, requests, pandas), Excel.

## Author

Manju Suthar
