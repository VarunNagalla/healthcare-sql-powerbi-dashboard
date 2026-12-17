-- =====================================================================
-- 04_kpi_views.sql
-- Star-schema views (dim_* / fact_*) that exclude rows failing DQ rules,
-- plus KPI views built with CTEs and window functions. Power BI imports
-- the analytics.* views (see powerbi/power_query/).
-- =====================================================================

-- ---------- Dimensions ----------
CREATE OR REPLACE VIEW analytics.dim_patient AS
SELECT patient_id,
       gender,
       birth_date,
       DATE_PART('year', AGE(DATE '2025-12-31', birth_date))::INT AS age_at_period_end,
       CASE
           WHEN AGE(DATE '2025-12-31', birth_date) < INTERVAL '18 years' THEN '0-17'
           WHEN AGE(DATE '2025-12-31', birth_date) < INTERVAL '35 years' THEN '18-34'
           WHEN AGE(DATE '2025-12-31', birth_date) < INTERVAL '50 years' THEN '35-49'
           WHEN AGE(DATE '2025-12-31', birth_date) < INTERVAL '65 years' THEN '50-64'
           ELSE '65+'
       END AS age_band,
       zip3,
       payer_type,
       enrollment_date
FROM raw.patients;

CREATE OR REPLACE VIEW analytics.dim_provider AS
SELECT provider_id,
       NULLIF(TRIM(npi), '') AS npi,
       provider_name,
       specialty,
       facility_name,
       state,
       network_status
FROM raw.providers;

CREATE OR REPLACE VIEW analytics.dim_date AS
SELECT d::DATE                          AS date_key,
       EXTRACT(YEAR FROM d)::INT        AS year,
       EXTRACT(QUARTER FROM d)::INT     AS quarter,
       EXTRACT(MONTH FROM d)::INT       AS month,
       TO_CHAR(d, 'Mon YYYY')           AS month_label,
       DATE_TRUNC('month', d)::DATE     AS month_start
FROM GENERATE_SERIES(DATE '2024-01-01', DATE '2026-03-31', INTERVAL '1 day') AS g(d);

-- ---------- Facts (DQ-filtered) ----------
CREATE OR REPLACE VIEW analytics.fact_encounter AS
SELECT e.encounter_id,
       e.patient_id,
       e.provider_id,
       e.encounter_type,
       e.admit_date,
       e.discharge_date,
       (e.discharge_date - e.admit_date) AS length_of_stay_days,
       e.primary_dx_code,
       e.primary_dx_desc
FROM raw.encounters e
WHERE e.encounter_id NOT IN (SELECT encounter_id FROM dq.invalid_encounter_dates);

CREATE OR REPLACE VIEW analytics.fact_claim AS
WITH dedup AS (                       -- keep one row per claim_id
    SELECT c.*,
           ROW_NUMBER() OVER (PARTITION BY c.claim_id ORDER BY c.submitted_date) AS rn
    FROM raw.claims c
)
SELECT d.claim_id, d.encounter_id, d.patient_id, d.provider_id, d.payer_type,
       d.service_date, d.submitted_date, d.paid_date,
       d.billed_amount, d.allowed_amount, d.paid_amount,
       d.claim_status, NULLIF(d.denial_reason, '') AS denial_reason,
       (d.paid_date - d.submitted_date) AS days_to_payment
FROM dedup d
WHERE d.rn = 1
  AND d.claim_id NOT IN (SELECT claim_id FROM dq.invalid_amounts)
  AND d.claim_id NOT IN (SELECT claim_id FROM dq.orphan_claims);

-- ---------- KPI: monthly claims performance with MoM change and rolling 3-month ----------
CREATE OR REPLACE VIEW analytics.kpi_claims_monthly AS
WITH monthly AS (
    SELECT DATE_TRUNC('month', service_date)::DATE           AS month_start,
           COUNT(*)                                           AS claim_count,
           SUM(billed_amount)                                 AS billed_amount,
           SUM(allowed_amount)                                AS allowed_amount,
           SUM(paid_amount)                                   AS paid_amount,
           COUNT(*) FILTER (WHERE claim_status = 'Denied')    AS denied_count,
           AVG(days_to_payment) FILTER (WHERE claim_status = 'Paid') AS avg_days_to_payment
    FROM analytics.fact_claim
    GROUP BY 1
)
SELECT month_start,
       claim_count,
       billed_amount,
       paid_amount,
       ROUND(denied_count::NUMERIC / NULLIF(claim_count, 0), 4)              AS denial_rate,
       ROUND(paid_amount / NULLIF(allowed_amount, 0), 4)                     AS collection_rate,
       ROUND(avg_days_to_payment, 1)                                          AS avg_days_to_payment,
       paid_amount - LAG(paid_amount) OVER (ORDER BY month_start)             AS paid_mom_change,
       ROUND(AVG(paid_amount) OVER (ORDER BY month_start
                                    ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS paid_rolling_3m_avg,
       SUM(paid_amount) OVER (PARTITION BY DATE_PART('year', month_start)
                              ORDER BY month_start)                           AS paid_ytd
FROM monthly;

-- ---------- KPI: 30-day inpatient readmissions (LEAD over each patient's stays) ----------
CREATE OR REPLACE VIEW analytics.kpi_readmissions AS
WITH inpatient AS (
    SELECT patient_id, encounter_id, admit_date, discharge_date,
           LEAD(admit_date)   OVER (PARTITION BY patient_id ORDER BY admit_date) AS next_admit_date,
           LEAD(encounter_id) OVER (PARTITION BY patient_id ORDER BY admit_date) AS next_encounter_id
    FROM analytics.fact_encounter
    WHERE encounter_type = 'Inpatient'
)
SELECT patient_id,
       encounter_id                              AS index_encounter_id,
       discharge_date,
       next_encounter_id,
       next_admit_date,
       (next_admit_date - discharge_date)        AS days_to_readmit,
       CASE WHEN next_admit_date - discharge_date BETWEEN 0 AND 30 THEN 1 ELSE 0 END AS is_30d_readmit
FROM inpatient;

-- ---------- KPI: provider scorecard with rankings ----------
CREATE OR REPLACE VIEW analytics.kpi_provider_scorecard AS
WITH prov AS (
    SELECT p.provider_id, p.provider_name, p.specialty, p.facility_name, p.network_status,
           COUNT(DISTINCT e.encounter_id)                         AS encounters,
           COUNT(DISTINCT e.patient_id)                           AS unique_patients,
           COALESCE(SUM(c.paid_amount), 0)                        AS paid_amount,
           AVG(CASE WHEN c.claim_status = 'Denied' THEN 1.0 ELSE 0 END) AS denial_rate
    FROM analytics.dim_provider p
    LEFT JOIN analytics.fact_encounter e ON e.provider_id  = p.provider_id
    LEFT JOIN analytics.fact_claim     c ON c.encounter_id = e.encounter_id
    GROUP BY p.provider_id, p.provider_name, p.specialty, p.facility_name, p.network_status
)
SELECT prov.*,
       RANK()       OVER (ORDER BY paid_amount DESC)                         AS paid_rank_overall,
       DENSE_RANK() OVER (PARTITION BY specialty ORDER BY paid_amount DESC)  AS paid_rank_in_specialty,
       NTILE(4)     OVER (ORDER BY denial_rate)                              AS denial_rate_quartile,
       ROUND(100.0 * paid_amount / SUM(paid_amount) OVER (), 2)              AS pct_of_total_paid
FROM prov;

-- ---------- KPI: denial reasons Pareto ----------
CREATE OR REPLACE VIEW analytics.kpi_denial_pareto AS
WITH reasons AS (
    SELECT denial_reason, COUNT(*) AS denied_claims, SUM(billed_amount) AS denied_billed
    FROM analytics.fact_claim
    WHERE claim_status = 'Denied'
    GROUP BY denial_reason
)
SELECT denial_reason,
       denied_claims,
       denied_billed,
       ROUND(100.0 * SUM(denied_claims) OVER (ORDER BY denied_claims DESC, denial_reason)
             / SUM(denied_claims) OVER (), 1) AS cumulative_pct
FROM reasons;

-- ---------- KPI: utilization per 1,000 members by payer ----------
CREATE OR REPLACE VIEW analytics.kpi_utilization_by_payer AS
WITH members AS (
    SELECT payer_type, COUNT(*) AS member_count FROM analytics.dim_patient GROUP BY payer_type
),
visits AS (
    SELECT p.payer_type, e.encounter_type, COUNT(*) AS encounter_count
    FROM analytics.fact_encounter e
    JOIN analytics.dim_patient p ON p.patient_id = e.patient_id
    GROUP BY p.payer_type, e.encounter_type
)
SELECT v.payer_type,
       v.encounter_type,
       v.encounter_count,
       m.member_count,
       ROUND(1000.0 * v.encounter_count / m.member_count, 1) AS encounters_per_1000
FROM visits v
JOIN members m USING (payer_type);
