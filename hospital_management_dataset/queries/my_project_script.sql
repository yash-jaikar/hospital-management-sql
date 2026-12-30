CREATE DATABASE hospital_management;
USE hospital_management;

CREATE TABLE patients (patient_id VARCHAR(8) PRIMARY KEY, first_name VARCHAR(20), last_name VARCHAR(20), gender VARCHAR(4) CHECK (gender = "M" or gender = "F"), date_of_birth DATE, contact_number INT, address CHAR, registration_date DATE, insurance_provider VARCHAR(30), insurance_number VARCHAR(15));
ALTER TABLE patients MODIFY COLUMN contact_number BIGINT;
ALTER TABLE patients MODIFY COLUMN address TEXT;
ALTER TABLE patients ADD COLUMN email VARCHAR (30);

CREATE TABLE doctors (doctor_id VARCHAR (10) PRIMARY KEY, first_name VARCHAR(20), last_name VARCHAR(20), specialization VARCHAR(30), phone_number INT, years_experience INT, hospital_branch VARCHAR(30), email VARCHAR(30));
ALTER TABLE doctors MODIFY COLUMN phone_number BIGINT;

CREATE TABLE appointments(appointment_id VARCHAR(8) PRIMARY KEY, patient_id VARCHAR(8), doctor_id VARCHAR(8), appointment_date DATE, appointment_time TIME, reason_for_visit VARCHAR(30), status VARCHAR(30), CONSTRAINT pt_id_foreign FOREIGN KEY (patient_id) REFERENCES patients (patient_id),CONSTRAINT dt_id_foreign FOREIGN KEY (doctor_id) REFERENCES doctors(doctor_id));

CREATE TABLE treatments (treatment_id VARCHAR(8) PRIMARY KEY, appointment_id VARCHAR(8), treatment_type VARCHAR(20), description CHAR, cost DECIMAL(10,2), treatment_date DATE, CONSTRAINT app_id_foreign FOREIGN KEY (appointment_id) REFERENCES appointments(appointment_id));
ALTER TABLE treatments MODIFY COLUMN description TEXT;

CREATE TABLE billing (bill_id VARCHAR(8) PRIMARY KEY, patient_id VARCHAR(8), treatment_id VARCHAR(8), bill_date DATE, amount DECIMAL(10,2), payment_method VARCHAR(20), payment_status VARCHAR(20), CONSTRAINT fk_pt_id FOREIGN KEY (patient_id) REFERENCES patients(patient_id), CONSTRAINT fk_tt_id FOREIGN KEY (treatment_id) REFERENCES treatments(treatment_id));

SHOW TABLES;
DESC patients;
SELECT * FROM patients;

-- Paid vs. Pending and Failed Revenue by Payment Method: What is the total billed amount, share of revenue, 
-- and bill count across each payment_status (Paid, Pending, Failed) and payment_method (Cash, Card, Insurance)?



SELECT * FROM appointments;
SELECT * FROM billing;
SELECT * FROM doctors;
SELECT * FROM patients;
SELECT * FROM treatments;

SELECT SUM(amount) FROM billing;
-- 551249.85

-- insurance_provider from patients join on patient_id
-- payment_status from billing join on patient_id


-- ============================================================================
-- HOSPITAL MANAGEMENT DATASET - VERIFIED MYSQL QUERIES
-- Exact Tables & Columns:
--   patients:     patient_id, first_name, last_name, gender, date_of_birth,
--                 contact_number, address, registration_date,
--                 insurance_provider, insurance_number, email
--   doctors:      doctor_id, first_name, last_name, specialization,
--                 phone_number, years_experience, hospital_branch, email
--   appointments: appointment_id, patient_id, doctor_id, appointment_date,
--                 appointment_time, reason_for_visit, status
--   treatments:   treatment_id, appointment_id, treatment_type, description,
--                 cost, treatment_date
--   billing:      bill_id, patient_id, treatment_id, bill_date, amount,
--                 payment_method, payment_status
-- ============================================================================

USE hospital_management;

-- ============================================================================
-- 1. Paid vs. Pending and Failed Revenue by Payment Method
-- Technique: Clauses (GROUP BY, ORDER BY) + Window Share (SUM OVER)
-- ============================================================================
SELECT
    payment_method,
    payment_status,
    COUNT(bill_id) AS bill_count,
    ROUND(SUM(amount), 2) AS total_billed_amount,
    ROUND(
        (SUM(amount) * 100.0) / NULLIF(SUM(SUM(amount)) OVER (), 0),
        2
    ) AS pct_of_overall_billing
FROM billing
GROUP BY payment_method, payment_status
ORDER BY payment_method, total_billed_amount DESC;

-- ============================================================================
-- 2. Revenue Leakage & Unpaid Balances by Insurance Provider
-- Technique: CTE + Conditional Aggregation (CASE) + HAVING
-- ============================================================================
WITH insurance_billing AS (
    SELECT
        p.insurance_provider,
        SUM(CASE WHEN b.payment_status = 'Paid' THEN b.amount ELSE 0 END) AS paid_amount,
        SUM(CASE WHEN b.payment_status = 'Pending' THEN b.amount ELSE 0 END) AS pending_amount,
        SUM(CASE WHEN b.payment_status = 'Failed' THEN b.amount ELSE 0 END) AS failed_amount,
        SUM(b.amount) AS total_billed_amount
    FROM billing b
    JOIN patients p ON b.patient_id = p.patient_id
    WHERE p.insurance_provider IS NOT NULL
    GROUP BY p.insurance_provider
)
SELECT
    insurance_provider,
    ROUND(paid_amount, 2) AS paid_amount,
    ROUND(pending_amount, 2) AS pending_amount,
    ROUND(failed_amount, 2) AS failed_amount,
    ROUND(pending_amount + failed_amount, 2) AS unpaid_or_failed_total,
    ROUND(
        ((pending_amount + failed_amount) * 100.0) / NULLIF(total_billed_amount, 0),
        2
    ) AS leakage_pct
FROM insurance_billing
HAVING (pending_amount + failed_amount) > 0
ORDER BY unpaid_or_failed_total DESC;


-- ============================================================================
-- 3. Monthly Billing Trends & Month-over-Month Growth
-- Technique: CTE + Window Function (LAG)
-- ============================================================================
WITH monthly_revenue AS (
    SELECT
        DATE_FORMAT(b.bill_date, '%Y-%m') AS billing_month,
        COUNT(b.bill_id) AS total_bills,
        SUM(b.amount) AS monthly_billed_amount
    FROM billing b
    WHERE b.bill_date IS NOT NULL
    GROUP BY DATE_FORMAT(b.bill_date, '%Y-%m')
)
SELECT
    billing_month,
    total_bills,
    ROUND(monthly_billed_amount, 2) AS monthly_billed_amount,
    ROUND(LAG(monthly_billed_amount) OVER (ORDER BY billing_month), 2) AS prev_month_amount,
    ROUND(
        ((monthly_billed_amount - LAG(monthly_billed_amount) OVER (ORDER BY billing_month)) * 100.0)
        / NULLIF(LAG(monthly_billed_amount) OVER (ORDER BY billing_month), 0),
        2
    ) AS mom_growth_pct
FROM monthly_revenue
ORDER BY billing_month;

SELECT * FROM appointments;
-- ============================================================================
-- 4. High-Value Bills Above Average
-- Technique: Window Functions (AVG OVER, AVG OVER PARTITION BY) + CTE Filter
-- ============================================================================
WITH benchmarked_bills AS (
    SELECT
        bill_id,
        patient_id,
        treatment_id,
        payment_method,
        payment_status,
        amount,
        AVG(amount) OVER () AS overall_avg_bill,
        AVG(amount) OVER (PARTITION BY b.payment_method) AS method_avg_bill
    FROM billing b
)
SELECT
    bill_id,
    patient_id,
    treatment_id,
    payment_method,
    payment_status,
    ROUND(amount, 2) AS bill_amount,
    ROUND(overall_avg_bill, 2) AS overall_avg_bill,
    ROUND(method_avg_bill, 2) AS method_avg_bill,
    ROUND(amount - method_avg_bill, 2) AS above_method_avg_by
FROM benchmarked_bills
WHERE amount > overall_avg_bill
  AND amount > method_avg_bill
ORDER BY bill_amount DESC;


-- ============================================================================
-- 5. Treatment Cost vs. Final Billed Amount Variance
-- Technique: Clauses (JOIN, WHERE, GROUP BY, ORDER BY)
-- ============================================================================
SELECT
    t.treatment_type,
    COUNT(t.treatment_id) AS completed_treatments_cnt,
    ROUND(AVG(t.cost), 2) AS avg_treatment_cost,
    ROUND(AVG(b.amount), 2) AS avg_billed_amount,
    ROUND(AVG(b.amount - t.cost), 2) AS avg_billing_vs_cost_diff,
    ROUND(SUM(b.amount - t.cost), 2) AS total_billing_vs_cost_diff
FROM treatments t
JOIN appointments a ON t.appointment_id = a.appointment_id
LEFT JOIN billing b ON t.treatment_id = b.treatment_id
WHERE a.status = 'Completed'
GROUP BY t.treatment_type
ORDER BY total_billing_vs_cost_diff DESC;

SELECT * FROM treatments;
SELECT * FROM billing;

-- ============================================================================
-- 6. Top Doctors by Completed Appointments & Billed Revenue
-- Technique: CTE + Window Function (DENSE_RANK)
-- ============================================================================
WITH doctor_performance AS (
    SELECT
        d.doctor_id,
        CONCAT(d.first_name, ' ', d.last_name) AS doctor_name,
        d.specialization,
        d.hospital_branch,
        COUNT(DISTINCT CASE WHEN a.status = 'Completed' THEN a.appointment_id END) AS completed_appointments,
        COALESCE(SUM(CASE WHEN b.payment_status = 'Paid' THEN b.amount ELSE 0 END), 0) AS paid_revenue
    FROM doctors d
    LEFT JOIN appointments a ON d.doctor_id = a.doctor_id
    LEFT JOIN treatments t ON a.appointment_id = t.appointment_id
    LEFT JOIN billing b ON t.treatment_id = b.treatment_id
    GROUP BY d.doctor_id, d.first_name, d.last_name, d.specialization, d.hospital_branch
)
SELECT
    doctor_id,
    doctor_name,
    specialization,
    hospital_branch,
    completed_appointments,
    ROUND(paid_revenue, 2) AS paid_revenue,
    DENSE_RANK() OVER (
        PARTITION BY specialization
        ORDER BY paid_revenue DESC, completed_appointments DESC
    ) AS rank_in_specialization
FROM doctor_performance
ORDER BY specialization, rank_in_specialization;


-- ============================================================================
-- 7. Doctor Workload vs. Specialization Benchmark
-- Technique: CTE + Window Function (AVG OVER PARTITION BY)
-- ============================================================================

SELECT * FROM doctors;

WITH doctor_counts AS (
    SELECT
        d.doctor_id,
        CONCAT(d.first_name, ' ', d.last_name) AS doctor_name,
        d.specialization,
        COUNT(a.appointment_id) AS appointment_count
    FROM doctors d
    LEFT JOIN appointments a ON d.doctor_id = a.doctor_id
    GROUP BY d.doctor_id, d.first_name, d.last_name, d.specialization
),
benchmarked_doctors AS (
    SELECT
        doctor_id,
        doctor_name,
        specialization,
        appointment_count,
        AVG(appointment_count) OVER (PARTITION BY specialization) AS avg_spec_appointments
    FROM doctor_counts
)
SELECT
    doctor_id,
    doctor_name,
    specialization,
    appointment_count,
    ROUND(avg_spec_appointments, 2) AS avg_spec_appointments,
    ROUND(appointment_count - avg_spec_appointments, 2) AS above_benchmark_by
FROM benchmarked_doctors
WHERE appointment_count > avg_spec_appointments
ORDER BY above_benchmark_by DESC;


-- ============================================================================
-- 8. Hospital Branch & Experience Tier Comparison
-- Technique: Clauses (CASE, LEFT JOIN, GROUP BY, ORDER BY)
-- ============================================================================
SELECT
    d.hospital_branch,
    CASE
        WHEN d.years_experience < 5 THEN 'Junior (<5 yrs)'
        WHEN d.years_experience BETWEEN 5 AND 10 THEN 'Mid (5-10 yrs)'
        ELSE 'Senior (10+ yrs)'
    END AS experience_tier,
    COUNT(DISTINCT d.doctor_id) AS doctor_count,
    COUNT(DISTINCT a.appointment_id) AS total_appointments,
    ROUND(
        (COUNT(DISTINCT CASE WHEN a.status = 'Completed' THEN a.appointment_id END) * 100.0)
        / NULLIF(COUNT(DISTINCT a.appointment_id), 0),
        2
    ) AS completion_rate_pct,
    ROUND(COALESCE(SUM(t.cost), 0), 2) AS total_treatment_revenue
FROM doctors d
LEFT JOIN appointments a ON d.doctor_id = a.doctor_id
LEFT JOIN treatments t ON a.appointment_id = t.appointment_id
GROUP BY
    d.hospital_branch,
    CASE
        WHEN d.years_experience < 5 THEN 'Junior (<5 yrs)'
        WHEN d.years_experience BETWEEN 5 AND 10 THEN 'Mid (5-10 yrs)'
        ELSE 'Senior (10+ yrs)'
    END
ORDER BY d.hospital_branch, total_treatment_revenue DESC;


-- ============================================================================
-- 9. Appointment Outcomes & Cancellation / No-Show Rate
-- Technique: CTE + Window Function (SUM OVER PARTITION BY)
-- ============================================================================
WITH visit_status_counts AS (
    SELECT
        COALESCE(a.reason_for_visit, 'Unspecified') AS reason_for_visit,
        a.status,
        COUNT(a.appointment_id) AS status_count
    FROM appointments a
    GROUP BY COALESCE(a.reason_for_visit, 'Unspecified'), a.status
)
SELECT
    reason_for_visit,
    status,
    status_count,
    SUM(status_count) OVER (PARTITION BY reason_for_visit) AS total_reason_appointments,
    ROUND(
        (status_count * 100.0) / NULLIF(SUM(status_count) OVER (PARTITION BY reason_for_visit), 0),
        2
    ) AS status_share_pct
FROM visit_status_counts
ORDER BY
    CASE WHEN status IN ('Cancelled', 'No-show') THEN 0 ELSE 1 END,
    status_count DESC;


-- ============================================================================
-- 10. Monthly Appointment Volume & Growth
-- Technique: CTE + Window Function (LAG)
-- ============================================================================
WITH monthly_appointments AS (
    SELECT
        DATE_FORMAT(a.appointment_date, '%Y-%m') AS appt_month,
        COUNT(a.appointment_id) AS appointment_count
    FROM appointments a
    WHERE a.appointment_date IS NOT NULL
    GROUP BY DATE_FORMAT(a.appointment_date, '%Y-%m')
)
SELECT
    appt_month,
    appointment_count,
    LAG(appointment_count) OVER (ORDER BY appt_month) AS prev_month_appointments,
    (appointment_count - LAG(appointment_count) OVER (ORDER BY appt_month)) AS mom_diff,
    ROUND(
        ((appointment_count - LAG(appointment_count) OVER (ORDER BY appt_month)) * 100.0)
        / NULLIF(LAG(appointment_count) OVER (ORDER BY appt_month), 0),
        2
    ) AS mom_growth_pct
FROM monthly_appointments
ORDER BY appt_month;


-- ============================================================================
-- 11. Patient Demographics & Repeat Visit Behavior
-- Technique: Clauses (TIMESTAMPDIFF age bucketing, LEFT JOIN, GROUP BY, HAVING)
-- ============================================================================
SELECT
    CASE
        WHEN TIMESTAMPDIFF(YEAR, p.date_of_birth, CURDATE()) < 18 THEN 'Under 18'
        WHEN TIMESTAMPDIFF(YEAR, p.date_of_birth, CURDATE()) BETWEEN 18 AND 35 THEN '18-35'
        WHEN TIMESTAMPDIFF(YEAR, p.date_of_birth, CURDATE()) BETWEEN 36 AND 55 THEN '36-55'
        WHEN TIMESTAMPDIFF(YEAR, p.date_of_birth, CURDATE()) BETWEEN 56 AND 70 THEN '56-70'
        ELSE '71+'
    END AS age_group,
    p.gender,
    p.insurance_provider,
    COUNT(DISTINCT p.patient_id) AS distinct_patients,
    COUNT(DISTINCT a.appointment_id) AS total_visits,
    ROUND(COUNT(DISTINCT a.appointment_id) / NULLIF(COUNT(DISTINCT p.patient_id), 0), 2) AS visits_per_patient,
    ROUND(COALESCE(SUM(t.cost), 0), 2) AS total_treatment_cost,
    ROUND(COALESCE(SUM(b.amount), 0), 2) AS total_billed_amount
FROM patients p
LEFT JOIN appointments a ON p.patient_id = a.patient_id
LEFT JOIN treatments t ON a.appointment_id = t.appointment_id
LEFT JOIN billing b ON t.treatment_id = b.treatment_id
GROUP BY
    CASE
        WHEN TIMESTAMPDIFF(YEAR, p.date_of_birth, CURDATE()) < 18 THEN 'Under 18'
        WHEN TIMESTAMPDIFF(YEAR, p.date_of_birth, CURDATE()) BETWEEN 18 AND 35 THEN '18-35'
        WHEN TIMESTAMPDIFF(YEAR, p.date_of_birth, CURDATE()) BETWEEN 36 AND 55 THEN '36-55'
        WHEN TIMESTAMPDIFF(YEAR, p.date_of_birth, CURDATE()) BETWEEN 56 AND 70 THEN '56-70'
        ELSE '71+'
    END,
    p.gender,
    p.insurance_provider
HAVING COUNT(DISTINCT a.appointment_id) > 0
ORDER BY total_billed_amount DESC;


-- ============================================================================
-- 12. Top Spending Patients per Insurance Provider
-- Technique: CTE + Window Function (DENSE_RANK)
-- ============================================================================
WITH patient_spend AS (
    SELECT
        COALESCE(p.insurance_provider, 'Self-Pay / Unknown') AS insurance_provider,
        p.patient_id,
        CONCAT(p.first_name, ' ', p.last_name) AS patient_name,
        COUNT(b.bill_id) AS bill_count,
        SUM(b.amount) AS total_billed_amount
    FROM patients p
    JOIN billing b ON p.patient_id = b.patient_id
    GROUP BY COALESCE(p.insurance_provider, 'Self-Pay / Unknown'), p.patient_id, p.first_name, p.last_name
),
ranked_patients AS (
    SELECT
        insurance_provider,
        patient_id,
        patient_name,
        bill_count,
        ROUND(total_billed_amount, 2) AS total_billed_amount,
        DENSE_RANK() OVER (
            PARTITION BY insurance_provider
            ORDER BY total_billed_amount DESC
        ) AS spend_rank
    FROM patient_spend
)
SELECT
    insurance_provider,
    spend_rank,
    patient_id,
    patient_name,
    bill_count,
    total_billed_amount
FROM ranked_patients
WHERE spend_rank <= 5
ORDER BY insurance_provider, spend_rank, total_billed_amount DESC;


-- ============================================================================
-- 13. Most Costly & Most Frequent Treatment Types
-- Technique: Clauses + Window Rank Comparison (DENSE_RANK)
-- ============================================================================
SELECT
    t.treatment_type,
    COUNT(t.treatment_id) AS procedure_count,
    ROUND(SUM(t.cost), 2) AS cumulative_cost,
    ROUND(AVG(t.cost), 2) AS avg_cost_per_procedure,
    DENSE_RANK() OVER (ORDER BY COUNT(t.treatment_id) DESC) AS frequency_rank,
    DENSE_RANK() OVER (ORDER BY SUM(t.cost) DESC) AS total_cost_rank
FROM treatments t
GROUP BY t.treatment_type
ORDER BY cumulative_cost DESC;


-- ============================================================================
-- 14. End-to-End Patient-to-Payment Audit (Parameterized Stored Procedure)
-- Technique: Stored Procedure + CTE + Multi-Table JOINs
-- ============================================================================
DELIMITER //

DROP PROCEDURE IF EXISTS sp_branch_specialization_billing_audit //

CREATE PROCEDURE sp_branch_specialization_billing_audit(
    IN p_hospital_branch VARCHAR(100),
    IN p_min_paid_amount DECIMAL(12,2)
)
BEGIN
    WITH audit_summary AS (
        SELECT
            d.hospital_branch,
            d.specialization,
            t.treatment_type,
            COUNT(DISTINCT p.patient_id) AS unique_patients,
            COUNT(DISTINCT a.appointment_id) AS total_appointments,
            COALESCE(SUM(CASE WHEN b.payment_status = 'Paid' THEN b.amount ELSE 0 END), 0) AS paid_revenue,
            COALESCE(SUM(CASE WHEN b.payment_status = 'Pending' THEN b.amount ELSE 0 END), 0) AS pending_balance
        FROM patients p
        JOIN appointments a ON p.patient_id = a.patient_id
        JOIN doctors d ON a.doctor_id = d.doctor_id
        LEFT JOIN treatments t ON a.appointment_id = t.appointment_id
        LEFT JOIN billing b ON t.treatment_id = b.treatment_id
        WHERE (p_hospital_branch IS NULL OR d.hospital_branch = p_hospital_branch)
        GROUP BY d.hospital_branch, d.specialization, t.treatment_type
    )
    SELECT
        hospital_branch,
        specialization,
        COALESCE(treatment_type, 'No Treatment Recorded') AS treatment_type,
        unique_patients,
        total_appointments,
        ROUND(paid_revenue, 2) AS paid_revenue,
        ROUND(pending_balance, 2) AS pending_balance
    FROM audit_summary
    WHERE paid_revenue >= p_min_paid_amount
      AND pending_balance > 0
    ORDER BY paid_revenue DESC, pending_balance DESC;
END //

DELIMITER ;

-- Example call: filter by a specific branch (or pass NULL for all branches) and minimum paid revenue
CALL sp_branch_specialization_billing_audit(NULL, 0.00);