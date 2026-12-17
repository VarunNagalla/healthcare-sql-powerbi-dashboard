/* =====================================================================
   01_schema_and_kpis_tsql.sql  (SQL Server 2019+ / Azure SQL)
   T-SQL port of the PostgreSQL scripts for teams on the Microsoft stack.
   The PostgreSQL scripts are the ones exercised in CI; this file is a
   hand port of the schema, load and two representative KPI views.
   ===================================================================== */

IF SCHEMA_ID('raw') IS NULL EXEC('CREATE SCHEMA raw');
IF SCHEMA_ID('analytics') IS NULL EXEC('CREATE SCHEMA analytics');
GO

DROP TABLE IF EXISTS raw.claims, raw.encounters, raw.patients, raw.providers;
GO

CREATE TABLE raw.providers (
    provider_id VARCHAR(10) NOT NULL, npi VARCHAR(10), provider_name VARCHAR(100),
    specialty VARCHAR(50), facility_name VARCHAR(100), state CHAR(2), network_status VARCHAR(20));
CREATE TABLE raw.patients (
    patient_id VARCHAR(10) NOT NULL, gender CHAR(1), birth_date DATE, zip3 CHAR(3),
    payer_type VARCHAR(20), enrollment_date DATE);
CREATE TABLE raw.encounters (
    encounter_id VARCHAR(12) NOT NULL, patient_id VARCHAR(10), provider_id VARCHAR(10),
    encounter_type VARCHAR(20), admit_date DATE, discharge_date DATE,
    primary_dx_code VARCHAR(10), primary_dx_desc VARCHAR(100));
CREATE TABLE raw.claims (
    claim_id VARCHAR(12) NOT NULL, encounter_id VARCHAR(12), patient_id VARCHAR(10),
    provider_id VARCHAR(10), payer_type VARCHAR(20), service_date DATE, submitted_date DATE,
    paid_date DATE, billed_amount DECIMAL(12,2), allowed_amount DECIMAL(12,2),
    paid_amount DECIMAL(12,2), claim_status VARCHAR(10), denial_reason VARCHAR(100));
GO

/* Load: adjust the path to where you cloned the repo */
-- BULK INSERT raw.providers  FROM 'C:\repos\healthcare-sql-powerbi-dashboard\data\raw\providers.csv'  WITH (FORMAT = 'CSV', FIRSTROW = 2);
-- BULK INSERT raw.patients   FROM 'C:\repos\healthcare-sql-powerbi-dashboard\data\raw\patients.csv'   WITH (FORMAT = 'CSV', FIRSTROW = 2);
-- BULK INSERT raw.encounters FROM 'C:\repos\healthcare-sql-powerbi-dashboard\data\raw\encounters.csv' WITH (FORMAT = 'CSV', FIRSTROW = 2);
-- BULK INSERT raw.claims     FROM 'C:\repos\healthcare-sql-powerbi-dashboard\data\raw\claims.csv'     WITH (FORMAT = 'CSV', FIRSTROW = 2);
GO

CREATE OR ALTER VIEW analytics.kpi_claims_monthly AS
WITH dedup AS (
    SELECT c.*, ROW_NUMBER() OVER (PARTITION BY c.claim_id ORDER BY c.submitted_date) AS rn
    FROM raw.claims c
    WHERE c.paid_amount >= 0
),
monthly AS (
    SELECT DATEFROMPARTS(YEAR(service_date), MONTH(service_date), 1) AS month_start,
           COUNT(*)                                                    AS claim_count,
           SUM(allowed_amount)                                         AS allowed_amount,
           SUM(paid_amount)                                            AS paid_amount,
           SUM(CASE WHEN claim_status = 'Denied' THEN 1 ELSE 0 END)    AS denied_count,
           AVG(CASE WHEN claim_status = 'Paid'
                    THEN CAST(DATEDIFF(DAY, submitted_date, paid_date) AS DECIMAL(9,2)) END) AS avg_days_to_payment
    FROM dedup
    WHERE rn = 1
    GROUP BY DATEFROMPARTS(YEAR(service_date), MONTH(service_date), 1)
)
SELECT month_start, claim_count, paid_amount,
       CAST(denied_count * 1.0 / NULLIF(claim_count, 0) AS DECIMAL(6,4)) AS denial_rate,
       CAST(paid_amount / NULLIF(allowed_amount, 0) AS DECIMAL(6,4))    AS collection_rate,
       avg_days_to_payment,
       paid_amount - LAG(paid_amount) OVER (ORDER BY month_start)        AS paid_mom_change,
       AVG(paid_amount) OVER (ORDER BY month_start ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS paid_rolling_3m_avg,
       SUM(paid_amount) OVER (PARTITION BY YEAR(month_start) ORDER BY month_start
                              ROWS UNBOUNDED PRECEDING)                   AS paid_ytd
FROM monthly;
GO

CREATE OR ALTER VIEW analytics.kpi_readmissions AS
WITH inpatient AS (
    SELECT patient_id, encounter_id, admit_date, discharge_date,
           LEAD(admit_date) OVER (PARTITION BY patient_id ORDER BY admit_date) AS next_admit_date
    FROM raw.encounters
    WHERE encounter_type = 'Inpatient' AND discharge_date >= admit_date
)
SELECT patient_id, encounter_id AS index_encounter_id, discharge_date, next_admit_date,
       DATEDIFF(DAY, discharge_date, next_admit_date) AS days_to_readmit,
       CASE WHEN DATEDIFF(DAY, discharge_date, next_admit_date) BETWEEN 0 AND 30 THEN 1 ELSE 0 END AS is_30d_readmit
FROM inpatient;
GO
