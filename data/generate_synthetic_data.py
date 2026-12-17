"""Generate a fully synthetic healthcare dataset (patients, providers, encounters, claims).

No real people, employers, clients, or PHI are used. Every value is produced by a
seeded random generator, so the output is reproducible:

    python data/generate_synthetic_data.py --seed 42 --patients 2000 --out data/raw

A small number of records are *deliberately* corrupted (see INJECT_DQ_ISSUES) so the
data-quality checks in sql/postgres/03_data_quality_checks.sql have something to find.
"""
from __future__ import annotations

import argparse
import csv
import random
from datetime import date, timedelta
from pathlib import Path

SPECIALTIES = [
    "Family Medicine", "Internal Medicine", "Cardiology", "Orthopedics",
    "Emergency Medicine", "Pediatrics", "Endocrinology", "Pulmonology",
]
FACILITIES = [
    "Lakeview Community Hospital", "Prairie Health Clinic", "Riverside Medical Center",
    "Northgate Outpatient Center", "Westbrook Family Practice",
]
STATES = ["IL", "IL", "IL", "IN", "WI"]
PAYER_TYPES = ["Commercial", "Medicare", "Medicaid", "Self-Pay"]
PAYER_WEIGHTS = [0.50, 0.25, 0.20, 0.05]
ENCOUNTER_TYPES = ["Outpatient", "Inpatient", "Emergency", "Telehealth"]
ENCOUNTER_WEIGHTS = [0.55, 0.12, 0.18, 0.15]
# Common ICD-10-CM codes used only as realistic-looking category labels.
DX_CODES = {
    "E11.9": "Type 2 diabetes without complications",
    "I10": "Essential hypertension",
    "J44.9": "COPD, unspecified",
    "I50.9": "Heart failure, unspecified",
    "M54.5": "Low back pain",
    "J06.9": "Acute upper respiratory infection",
    "N39.0": "Urinary tract infection",
    "Z00.00": "General adult exam",
}
DENIAL_REASONS = [
    "Missing prior authorization", "Duplicate claim", "Non-covered service",
    "Eligibility not verified", "Coding error",
]
BASE_COST = {"Outpatient": 250, "Inpatient": 9000, "Emergency": 1800, "Telehealth": 120}

START = date(2024, 1, 1)
END = date(2025, 12, 31)


def rand_date(rng: random.Random, start: date, end: date) -> date:
    return start + timedelta(days=rng.randint(0, (end - start).days))


def make_providers(rng: random.Random, n: int) -> list[dict]:
    rows = []
    for i in range(1, n + 1):
        rows.append({
            "provider_id": f"PRV{i:04d}",
            "npi": f"9{rng.randint(100000000, 999999999)}",  # starts with 9: not a real NPI range
            "provider_name": f"Provider {i:04d}",
            "specialty": rng.choice(SPECIALTIES),
            "facility_name": rng.choice(FACILITIES),
            "state": rng.choice(STATES),
            "network_status": rng.choices(["In-Network", "Out-of-Network"], [0.85, 0.15])[0],
        })
    return rows


def make_patients(rng: random.Random, n: int) -> list[dict]:
    rows = []
    for i in range(1, n + 1):
        birth = rand_date(rng, date(1940, 1, 1), date(2020, 12, 31))
        rows.append({
            "patient_id": f"PAT{i:06d}",
            "gender": rng.choice(["F", "M"]),
            "birth_date": birth.isoformat(),
            "zip3": rng.choice(["606", "604", "605", "600", "463", "531"]),
            "payer_type": rng.choices(PAYER_TYPES, PAYER_WEIGHTS)[0],
            "enrollment_date": rand_date(rng, date(2020, 1, 1), date(2024, 6, 30)).isoformat(),
        })
    return rows


def make_encounters_and_claims(rng, patients, providers, enc_per_patient: float):
    encounters, claims = [], []
    enc_id = claim_id = 0
    for p in patients:
        k = max(0, int(rng.gauss(enc_per_patient, 1.5)))
        for _ in range(k):
            enc_id += 1
            etype = rng.choices(ENCOUNTER_TYPES, ENCOUNTER_WEIGHTS)[0]
            prov = rng.choice(providers)
            admit = rand_date(rng, START, END)
            los = rng.randint(1, 9) if etype == "Inpatient" else 0
            dx = rng.choice(list(DX_CODES))
            encounters.append({
                "encounter_id": f"ENC{enc_id:07d}",
                "patient_id": p["patient_id"],
                "provider_id": prov["provider_id"],
                "encounter_type": etype,
                "admit_date": admit.isoformat(),
                "discharge_date": (admit + timedelta(days=los)).isoformat(),
                "primary_dx_code": dx,
                "primary_dx_desc": DX_CODES[dx],
            })
            claim_id += 1
            billed = round(BASE_COST[etype] * rng.uniform(0.6, 1.8) * (1 + 0.25 * los), 2)
            allowed = round(billed * rng.uniform(0.45, 0.85), 2)
            status = rng.choices(["Paid", "Denied", "Pending"], [0.82, 0.11, 0.07])[0]
            submitted = admit + timedelta(days=los + rng.randint(1, 20))
            paid_date = submitted + timedelta(days=rng.randint(7, 60)) if status == "Paid" else None
            paid = round(allowed * rng.uniform(0.80, 1.0), 2) if status == "Paid" else 0.0
            claims.append({
                "claim_id": f"CLM{claim_id:08d}",
                "encounter_id": f"ENC{enc_id:07d}",
                "patient_id": p["patient_id"],
                "provider_id": prov["provider_id"],
                "payer_type": p["payer_type"],
                "service_date": admit.isoformat(),
                "submitted_date": submitted.isoformat(),
                "paid_date": paid_date.isoformat() if paid_date else "",
                "billed_amount": f"{billed:.2f}",
                "allowed_amount": f"{allowed:.2f}",
                "paid_amount": f"{paid:.2f}",
                "claim_status": status,
                "denial_reason": rng.choice(DENIAL_REASONS) if status == "Denied" else "",
            })
    return encounters, claims


def inject_dq_issues(rng, providers, encounters, claims) -> None:
    """Deliberately add a handful of known defects for the DQ checks to catch."""
    providers[3]["npi"] = ""                                   # missing NPI
    claims.append(dict(claims[10]))                            # exact duplicate claim row
    claims[25]["paid_amount"] = "-125.00"                      # negative payment
    e = encounters[40]                                         # discharge before admit
    e["discharge_date"] = (date.fromisoformat(e["admit_date"]) - timedelta(days=2)).isoformat()
    claims[60]["patient_id"] = "PAT999999"                     # orphan patient reference


def write_csv(rows: list[dict], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--patients", type=int, default=2000)
    ap.add_argument("--providers", type=int, default=60)
    ap.add_argument("--encounters-per-patient", type=float, default=3.0)
    ap.add_argument("--out", default="data/raw")
    ap.add_argument("--no-dq-issues", action="store_true", help="skip injected defects")
    a = ap.parse_args()

    rng = random.Random(a.seed)
    providers = make_providers(rng, a.providers)
    patients = make_patients(rng, a.patients)
    encounters, claims = make_encounters_and_claims(rng, patients, providers, a.encounters_per_patient)
    if not a.no_dq_issues:
        inject_dq_issues(rng, providers, encounters, claims)

    out = Path(a.out)
    for name, rows in [("providers", providers), ("patients", patients),
                       ("encounters", encounters), ("claims", claims)]:
        write_csv(rows, out / f"{name}.csv")
        print(f"wrote {len(rows):>6} rows -> {out / (name + '.csv')}")


if __name__ == "__main__":
    main()
