# Power BI dashboards — Healthcare Claims & Utilization

**Author:** Varun Nagalla · Data Analyst | Data Engineer · [LinkedIn](https://www.linkedin.com/in/varunnagalla007)

This folder holds everything needed to build the Power BI report on top of the SQL views in
`sql/postgres/`: Power Query (M) queries, 24 DAX measures, a report theme and a step-by-step
build guide ([BUILD_PBIX.md](BUILD_PBIX.md)). All data is synthetic.

### Headline numbers (Overview page cards)

| Total paid | Claims | Denial rate | Avg days to payment | 30-day readmission rate |
|:---:|:---:|:---:|:---:|:---:|
| **$8.84M** | **5,128** | **10.3%** | **33.4** | **1.1%** |

<sub>Charts are rendered by GitHub (Mermaid) from the values in the `analytics.kpi_*` views, built from synthetic data with seed 42. `python scripts/render_previews.py` draws the same charts as SVG files.</sub>

## Report pages

### 1. Overview — revenue cycle at a glance
| Visual | Measure / field | Question it answers |
|---|---|---|
| KPI cards | Total Paid, Claim Count, Denial Rate, Avg Days to Payment, Readmission Rate 30D | How is the period performing overall? |
| Line chart | Total Paid and Paid Rolling 3M by month | Is collected revenue trending up or down once monthly noise is smoothed? |
| Bar chart | Denied Claims by `denial_reason` | Which denial reasons should the front office fix first? |
| Bar chart (Top N 10) | Total Paid by provider | Which providers drive the most paid volume? |
| Clustered column | Encounters per 1,000 Members by payer and encounter type | How does utilization differ between Commercial, Medicare, Medicaid and Self-Pay? |
| Line chart | Denial Rate by month | Are denials getting better or worse? |

```mermaid
xychart-beta
    title "Paid amount by service month (USD thousands): monthly bars, 3-month rolling average line"
    x-axis ["Jan 24", "Feb 24", "Mar 24", "Apr 24", "May 24", "Jun 24", "Jul 24", "Aug 24", "Sep 24", "Oct 24", "Nov 24", "Dec 24", "Jan 25", "Feb 25", "Mar 25", "Apr 25", "May 25", "Jun 25", "Jul 25", "Aug 25", "Sep 25", "Oct 25", "Nov 25", "Dec 25"]
    y-axis "Paid (USD thousands)" 0 --> 550
    bar [403, 266, 225, 458, 345, 353, 273, 484, 400, 350, 406, 293, 274, 284, 396, 392, 452, 454, 369, 356, 420, 328, 511, 342]
    line [403, 335, 298, 316, 343, 385, 324, 370, 386, 412, 386, 350, 324, 283, 318, 357, 413, 433, 425, 393, 382, 368, 420, 394]
```

```mermaid
xychart-beta
    title "Denied claims by reason"
    x-axis ["Duplicate claim", "Eligibility not verified", "Missing prior authorization", "Coding error", "Non-covered service"]
    y-axis "Denied claims" 0 --> 131
    bar [114, 112, 107, 99, 95]
```

```mermaid
xychart-beta
    title "Top 10 providers by paid amount (USD thousands)"
    x-axis ["P0011", "P0051", "P0020", "P0045", "P0052", "P0040", "P0012", "P0001", "P0043", "P0054"]
    y-axis "Paid (USD thousands)" 0 --> 295
    bar [257, 244, 242, 236, 234, 231, 227, 204, 198, 198]
```

Top 10 = P0011 Pediatrics, P0051 Endocrinology, P0020 Pulmonology, P0045 Pulmonology, P0052 Emergency Medicine, P0040 Family Medicine, P0012 Orthopedics, P0001 Internal Medicine, P0043 Pulmonology, P0054 Family Medicine.

**Encounters per 1,000 members by payer and encounter type**

| Encounters per 1,000 members | Emergency | Inpatient | Outpatient | Telehealth |
|---|---:|---:|---:|---:|
| Commercial | 492 | 304 | 1,410 | 378 |
| Medicare | 453 | 338 | 1,415 | 317 |
| Medicaid | 520 | 322 | 1,434 | 378 |
| Self-Pay | 395 | 303 | 1,092 | 342 |

```mermaid
xychart-beta
    title "Denial rate by service month (%)"
    x-axis ["Jan 24", "Feb 24", "Mar 24", "Apr 24", "May 24", "Jun 24", "Jul 24", "Aug 24", "Sep 24", "Oct 24", "Nov 24", "Dec 24", "Jan 25", "Feb 25", "Mar 25", "Apr 25", "May 25", "Jun 25", "Jul 25", "Aug 25", "Sep 25", "Oct 25", "Nov 25", "Dec 25"]
    y-axis "Denial rate (%)" 0 --> 20
    line [9.4, 9.8, 11.2, 11.4, 8.5, 11.5, 14.4, 9.6, 8.4, 12.9, 7.1, 12.4, 10.2, 12.5, 11.0, 8.6, 8.1, 8.7, 9.3, 8.3, 12.4, 9.6, 9.2, 12.6]
```

### 2. Providers — scorecard
Table of every provider with specialty, encounters, Total Paid, Denial Rate (red / amber / green
from `Denial Rate Color`) and `Provider Paid Rank`, with slicers for specialty, facility and
network status. Answers: who are the top providers inside each specialty, and who has an unusual
denial rate?

### 3. Utilization — care patterns
ED Visits, Average Length of Stay, length-of-stay bands (1-2 / 3-5 / 6+ days) and a diagnosis
breakdown of inpatient spend. Answers: where are members using the ED, and which diagnoses drive
inpatient cost?

### 4. Data Quality — can the numbers be trusted?
```mermaid
xychart-beta
    title "Data-quality rules: rows flagged (defects injected on purpose)"
    x-axis ["providers_missing_npi", "duplicate_claims", "invalid_amounts", "invalid_encounter_dates", "orphan_claims", "status_inconsistencies"]
    y-axis "Failed rows" 0 --> 3
    bar [1, 1, 1, 1, 1, 0]
```

Table of `dq.check_summary` with DQ Failed Rows and DQ Rules Passing cards. Every rule
(completeness, uniqueness, validity, referential integrity, consistency) shows how many rows it
flagged; flagged rows are excluded from the fact tables the other pages use.

## Data model
The diagram is in the main [README](../README.md#data-model).

Two fact tables (`fact_claim`, `fact_encounter`) and three dimensions (`dim_patient`,
`dim_provider`, `dim_date`), single-direction filters, and an inactive date relationship on
admit date that DAX turns on with `USERELATIONSHIP`.
