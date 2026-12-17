-- =====================================================================
-- 02_load.sql : load the synthetic CSVs with psql's client-side \copy.
-- Run from the repository root:  psql -d healthcare -f sql/postgres/02_load.sql
-- =====================================================================
\copy raw.providers  FROM 'data/raw/providers.csv'  WITH (FORMAT csv, HEADER true, NULL '')
\copy raw.patients   FROM 'data/raw/patients.csv'   WITH (FORMAT csv, HEADER true, NULL '')
\copy raw.encounters FROM 'data/raw/encounters.csv' WITH (FORMAT csv, HEADER true, NULL '')
\copy raw.claims     FROM 'data/raw/claims.csv'     WITH (FORMAT csv, HEADER true, NULL '')

SELECT 'providers'  AS table_name, COUNT(*) AS row_count FROM raw.providers
UNION ALL SELECT 'patients',   COUNT(*) FROM raw.patients
UNION ALL SELECT 'encounters', COUNT(*) FROM raw.encounters
UNION ALL SELECT 'claims',     COUNT(*) FROM raw.claims;
