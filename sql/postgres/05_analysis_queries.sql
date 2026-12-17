-- =====================================================================
-- 05_analysis_queries.sql : ad-hoc questions answered against the views.
-- =====================================================================

-- Q1. Headline KPIs for the whole period
SELECT COUNT(*)                                                   AS claims,
       SUM(paid_amount)                                           AS total_paid,
       ROUND(AVG((claim_status = 'Denied')::INT), 4)              AS denial_rate,
       ROUND(SUM(paid_amount) / NULLIF(SUM(allowed_amount), 0), 4) AS collection_rate,
       ROUND(AVG(days_to_payment) FILTER (WHERE claim_status = 'Paid'), 1) AS avg_days_to_payment
FROM analytics.fact_claim;

-- Q2. 30-day readmission rate and average length of stay
SELECT ROUND(AVG(is_30d_readmit), 4) AS readmit_30d_rate,
       (SELECT ROUND(AVG(length_of_stay_days), 2)
          FROM analytics.fact_encounter WHERE encounter_type = 'Inpatient') AS alos_days
FROM analytics.kpi_readmissions;

-- Q3. Top 3 providers by paid amount inside each specialty
SELECT specialty, provider_name, paid_amount, paid_rank_in_specialty
FROM analytics.kpi_provider_scorecard
WHERE paid_rank_in_specialty <= 3
ORDER BY specialty, paid_rank_in_specialty;

-- Q4. Diagnoses driving inpatient spend (multi-table join)
SELECT e.primary_dx_code, e.primary_dx_desc,
       COUNT(DISTINCT e.encounter_id) AS inpatient_stays,
       SUM(c.paid_amount)             AS paid_amount
FROM analytics.fact_encounter e
JOIN analytics.fact_claim c ON c.encounter_id = e.encounter_id
WHERE e.encounter_type = 'Inpatient'
GROUP BY e.primary_dx_code, e.primary_dx_desc
ORDER BY paid_amount DESC;

-- Q5. Patients with 3+ ED visits in any rolling 180-day window (window frame on dates)
WITH ed AS (
    SELECT patient_id, admit_date,
           COUNT(*) OVER (PARTITION BY patient_id ORDER BY admit_date
                          RANGE BETWEEN INTERVAL '180 days' PRECEDING AND CURRENT ROW) AS ed_visits_180d
    FROM analytics.fact_encounter
    WHERE encounter_type = 'Emergency'
)
SELECT patient_id, MAX(ed_visits_180d) AS max_ed_visits_180d
FROM ed
GROUP BY patient_id
HAVING MAX(ed_visits_180d) >= 3
ORDER BY max_ed_visits_180d DESC, patient_id;

-- Q6. Data-quality scorecard
SELECT * FROM dq.check_summary ORDER BY failed_rows DESC;
