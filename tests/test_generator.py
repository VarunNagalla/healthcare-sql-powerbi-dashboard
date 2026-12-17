"""Tests for the synthetic data generator and (optionally) the SQL data-quality layer."""
import csv
import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
GEN = ROOT / "data" / "generate_synthetic_data.py"


def generate(out: Path, *extra: str) -> dict[str, list[dict]]:
    subprocess.run([sys.executable, str(GEN), "--seed", "7", "--patients", "200",
                    "--out", str(out), *extra], check=True, capture_output=True)
    return {n: list(csv.DictReader((out / f"{n}.csv").open()))
            for n in ("providers", "patients", "encounters", "claims")}


def test_generator_is_deterministic(tmp_path):
    a = generate(tmp_path / "a")
    b = generate(tmp_path / "b")
    assert a == b


def test_clean_mode_has_no_defects(tmp_path):
    d = generate(tmp_path, "--no-dq-issues")
    claim_ids = [c["claim_id"] for c in d["claims"]]
    patient_ids = {p["patient_id"] for p in d["patients"]}
    assert len(claim_ids) == len(set(claim_ids))
    assert all(float(c["paid_amount"]) >= 0 for c in d["claims"])
    assert all(float(c["paid_amount"]) <= float(c["allowed_amount"]) <= float(c["billed_amount"])
               for c in d["claims"])
    assert all(c["patient_id"] in patient_ids for c in d["claims"])
    assert all(e["discharge_date"] >= e["admit_date"] for e in d["encounters"])
    assert all(p["npi"] for p in d["providers"])


def test_injected_defects_are_present(tmp_path):
    d = generate(tmp_path)
    claim_ids = [c["claim_id"] for c in d["claims"]]
    assert len(claim_ids) - len(set(claim_ids)) == 1
    assert sum(float(c["paid_amount"]) < 0 for c in d["claims"]) == 1
    assert sum(not p["npi"] for p in d["providers"]) == 1
    assert sum(e["discharge_date"] < e["admit_date"] for e in d["encounters"]) == 1


def test_no_real_npi_range(tmp_path):
    d = generate(tmp_path)
    # Real NPIs start with 1 or 2; synthetic ones start with 9.
    assert all(p["npi"].startswith("9") for p in d["providers"] if p["npi"])


@pytest.mark.skipif(not os.environ.get("PGDATABASE") or not shutil.which("psql"),
                    reason="PostgreSQL not configured (set PGHOST/PGUSER/PGDATABASE)")
def test_sql_dq_checks_catch_every_injected_defect():
    out = subprocess.run(
        ["psql", "-At", "-F", ",", "-c",
         "SELECT check_name, failed_rows FROM dq.check_summary ORDER BY check_name"],
        check=True, capture_output=True, text=True).stdout
    result = dict(line.split(",") for line in out.strip().splitlines())
    assert result == {
        "duplicate_claims": "1", "invalid_amounts": "1", "invalid_encounter_dates": "1",
        "orphan_claims": "1", "providers_missing_npi": "1", "status_inconsistencies": "0",
    }
