# Power BI dashboards — Healthcare Claims & Utilization

**Author:** Varun Nagalla · Data Analyst | Data Engineer · [LinkedIn](https://www.linkedin.com/in/varunnagalla007)

This folder holds everything needed to build the Power BI report on top of the SQL views in
`sql/postgres/`: Power Query (M) queries, 24 DAX measures, a report theme and a step-by-step
build guide ([BUILD_PBIX.md](BUILD_PBIX.md)). All data is synthetic.

![Dashboard overview](../images/dashboard_overview.svg)
<sub>Static preview rendered with Python from the same SQL views the report uses.</sub>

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
![Data quality scorecard](../images/data_quality.svg)

Table of `dq.check_summary` with DQ Failed Rows and DQ Rules Passing cards. Every rule
(completeness, uniqueness, validity, referential integrity, consistency) shows how many rows it
flagged; flagged rows are excluded from the fact tables the other pages use.

## Data model
![Star schema](../images/data_model.svg)

Two fact tables (`fact_claim`, `fact_encounter`) and three dimensions (`dim_patient`,
`dim_provider`, `dim_date`), single-direction filters, and an inactive date relationship on
admit date that DAX turns on with `USERELATIONSHIP`.
