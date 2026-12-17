-- =====================================================================
-- 03_data_quality_checks.sql
-- Each check returns the offending keys; dq.check_summary rolls them up so
-- one query (or one Power BI card) shows the health of every rule.
-- =====================================================================

-- 1. Completeness: providers missing an NPI
CREATE OR REPLACE VIEW dq.providers_missing_npi AS
SELECT provider_id, provider_name
FROM raw.providers
WHERE npi IS NULL OR TRIM(npi) = '';

-- 2. Uniqueness: duplicate claim_id rows (ROW_NUMBER keeps the first copy)
CREATE OR REPLACE VIEW dq.duplicate_claims AS
SELECT claim_id, dup_rank
FROM (
    SELECT claim_id,
           ROW_NUMBER() OVER (PARTITION BY claim_id ORDER BY submitted_date) AS dup_rank
    FROM raw.claims
) d
WHERE dup_rank > 1;

-- 3. Validity: negative or inconsistent money values
CREATE OR REPLACE VIEW dq.invalid_amounts AS
SELECT claim_id, billed_amount, allowed_amount, paid_amount
FROM raw.claims
WHERE paid_amount < 0
   OR allowed_amount < 0
   OR allowed_amount > billed_amount
   OR paid_amount   > allowed_amount;

-- 4. Validity: discharge before admit
CREATE OR REPLACE VIEW dq.invalid_encounter_dates AS
SELECT encounter_id, admit_date, discharge_date
FROM raw.encounters
WHERE discharge_date < admit_date;

-- 5. Referential integrity: claims pointing at unknown patients/encounters
CREATE OR REPLACE VIEW dq.orphan_claims AS
SELECT c.claim_id, c.patient_id, c.encounter_id
FROM raw.claims c
LEFT JOIN raw.patients   p ON p.patient_id   = c.patient_id
LEFT JOIN raw.encounters e ON e.encounter_id = c.encounter_id
WHERE p.patient_id IS NULL OR e.encounter_id IS NULL;

-- 6. Consistency: paid claims must carry a paid_date; denied claims a reason
CREATE OR REPLACE VIEW dq.status_inconsistencies AS
SELECT claim_id, claim_status, paid_date, denial_reason
FROM raw.claims
WHERE (claim_status = 'Paid'   AND paid_date IS NULL)
   OR (claim_status = 'Denied' AND (denial_reason IS NULL OR denial_reason = ''));

-- Roll-up used by the "Data Quality" page in Power BI
CREATE OR REPLACE VIEW dq.check_summary AS
SELECT 'providers_missing_npi'  AS check_name, 'Completeness'          AS dimension, COUNT(*) AS failed_rows FROM dq.providers_missing_npi
UNION ALL SELECT 'duplicate_claims',        'Uniqueness',            COUNT(*) FROM dq.duplicate_claims
UNION ALL SELECT 'invalid_amounts',         'Validity',              COUNT(*) FROM dq.invalid_amounts
UNION ALL SELECT 'invalid_encounter_dates', 'Validity',              COUNT(*) FROM dq.invalid_encounter_dates
UNION ALL SELECT 'orphan_claims',           'Referential integrity', COUNT(*) FROM dq.orphan_claims
UNION ALL SELECT 'status_inconsistencies',  'Consistency',           COUNT(*) FROM dq.status_inconsistencies;
