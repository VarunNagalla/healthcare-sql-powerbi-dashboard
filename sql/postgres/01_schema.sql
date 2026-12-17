SET client_min_messages = warning;
-- =====================================================================
-- 01_schema.sql  (PostgreSQL 14+)
-- Two layers:
--   raw.*       : landing tables, loaded as-is from CSV (no FKs, so defects can land)
--   analytics.* : cleaned views + KPI views consumed by Power BI (see 04_kpi_views.sql)
-- All data is synthetic (see data/generate_synthetic_data.py).
-- =====================================================================
DROP SCHEMA IF EXISTS analytics CASCADE;
DROP SCHEMA IF EXISTS dq CASCADE;
DROP SCHEMA IF EXISTS raw CASCADE;
CREATE SCHEMA raw;
CREATE SCHEMA dq;
CREATE SCHEMA analytics;

CREATE TABLE raw.providers (
    provider_id     VARCHAR(10)  NOT NULL,
    npi             VARCHAR(10),
    provider_name   VARCHAR(100),
    specialty       VARCHAR(50),
    facility_name   VARCHAR(100),
    state           CHAR(2),
    network_status  VARCHAR(20)
);

CREATE TABLE raw.patients (
    patient_id       VARCHAR(10) NOT NULL,
    gender           CHAR(1),
    birth_date       DATE,
    zip3             CHAR(3),
    payer_type       VARCHAR(20),
    enrollment_date  DATE
);

CREATE TABLE raw.encounters (
    encounter_id     VARCHAR(12) NOT NULL,
    patient_id       VARCHAR(10),
    provider_id      VARCHAR(10),
    encounter_type   VARCHAR(20),
    admit_date       DATE,
    discharge_date   DATE,
    primary_dx_code  VARCHAR(10),
    primary_dx_desc  VARCHAR(100)
);

CREATE TABLE raw.claims (
    claim_id         VARCHAR(12) NOT NULL,
    encounter_id     VARCHAR(12),
    patient_id       VARCHAR(10),
    provider_id      VARCHAR(10),
    payer_type       VARCHAR(20),
    service_date     DATE,
    submitted_date   DATE,
    paid_date        DATE,
    billed_amount    NUMERIC(12,2),
    allowed_amount   NUMERIC(12,2),
    paid_amount      NUMERIC(12,2),
    claim_status     VARCHAR(10),
    denial_reason    VARCHAR(100)
);

-- Helpful indexes for the join-heavy KPI views
CREATE INDEX ix_enc_patient   ON raw.encounters (patient_id, admit_date);
CREATE INDEX ix_enc_provider  ON raw.encounters (provider_id);
CREATE INDEX ix_claim_enc     ON raw.claims (encounter_id);
CREATE INDEX ix_claim_service ON raw.claims (service_date);
