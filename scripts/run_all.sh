#!/usr/bin/env bash
# Build the database end-to-end and export the KPI views to CSV.
# Usage: PGHOST=localhost PGUSER=postgres PGDATABASE=healthcare ./scripts/run_all.sh
set -euo pipefail
cd "$(dirname "$0")/.."

python data/generate_synthetic_data.py --seed 42

for f in 01_schema 02_load 03_data_quality_checks 04_kpi_views; do
  echo "==> sql/postgres/${f}.sql"
  psql -v ON_ERROR_STOP=1 -q -f "sql/postgres/${f}.sql"
done

mkdir -p exports
for v in analytics.kpi_claims_monthly analytics.kpi_provider_scorecard \
         analytics.kpi_denial_pareto analytics.kpi_utilization_by_payer \
         analytics.kpi_readmissions dq.check_summary; do
  out="exports/${v#*.}.csv"
  psql -v ON_ERROR_STOP=1 -q -c "\copy (SELECT * FROM ${v}) TO '${out}' WITH (FORMAT csv, HEADER true)"
  echo "exported ${v} -> ${out}"
done
