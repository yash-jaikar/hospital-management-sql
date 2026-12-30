# Hospital Management SQL Analytics (MySQL)

Relational MySQL analytics project covering patients, doctors, appointments, treatments, and billing.

## Dataset Overview
- `patients` (50 rows), `doctors` (10 rows), `appointments` (200 rows), `treatments` (200 rows), `billing` (200 rows)
- Total billed: $551,249.85 (`Paid`: $173,424.90, `Pending`: $184,612.01, `Failed`: $193,212.94)
- Appointment outcomes: Completed (23.0%), No-show (26.0%), Cancelled (25.5%), Scheduled (25.5%)

## Schema & Relationships
![EER Diagram](schema/eer_diagram.png)

## SQL Implementation (`sql/business_queries.sql`)
14 business queries covering:
- Clauses (`GROUP BY`, `HAVING`, `CASE`, joins)
- CTEs (`WITH`)
- Window functions (`LAG`, `DENSE_RANK`, `SUM/AVG OVER`)
- Parameterized stored procedure (`sp_branch_specialization_billing_audit`)

## How to Run
1. Create the database and tables using `schema/ddl_schema.sql`.
2. Import the five CSV files from `data/` in parent-to-child order.
3. Execute `sql/business_queries.sql` in MySQL Workbench or CLI.
