# Getting started — a beginner's step-by-step guide

**Project:** Healthcare Claims & Utilization Analytics (SQL + Power BI) · **Author:** Varun Nagalla

This guide assumes you have never run this project before. It walks through what the project does,
how to download it, how to create the data, how to run every piece, and how to build the dashboard.
Everything uses **synthetic (fake) data**, so nothing here is real patient information.

---

## 1. What does this project do? (the big picture)

Imagine a group of clinics that wants to answer: *How much money are we collecting? Why are insurance
claims being denied? Which doctors are busiest? Can we trust our data?*

This project answers those questions in four steps:

```
Step 1  Python script            makes fake patients, doctors, visits and insurance claims (CSV files)
Step 2  PostgreSQL database      loads the CSV files into tables ("raw" layer)
Step 3  SQL checks and views     finds bad rows (data quality), then builds clean tables and KPIs
Step 4  Power BI                 reads the clean tables and shows charts (the dashboard)
```

| Word | Plain meaning |
|---|---|
| **CSV** | A spreadsheet saved as plain text, one row per line |
| **SQL** | The language used to ask questions of a database |
| **View** | A saved SQL query that behaves like a table |
| **KPI** | Key Performance Indicator — a headline number such as "denial rate" |
| **Data quality (DQ) check** | A rule that finds bad data, such as a negative payment |
| **Star schema** | A simple layout: "fact" tables of events (claims, visits) surrounded by "dimension" tables that describe them (patients, doctors, dates) |
| **DAX** | The formula language inside Power BI |
| **Power Query (M)** | Power BI's tool for loading and cleaning data |

---

## 2. Install the tools (one time)

| Tool | Why you need it | Where to get it |
|---|---|---|
| **Git** | To download (clone) the project | https://git-scm.com/downloads |
| **Python 3.10+** | Runs the data generator and tests | https://www.python.org/downloads/ (Windows: tick "Add Python to PATH") |
| **PostgreSQL 14+** | The database | https://www.postgresql.org/download/ (remember the password you choose for user `postgres`) |
| **Power BI Desktop** (optional, Windows only) | Builds the dashboard | Microsoft Store or https://powerbi.microsoft.com/desktop |

Check they work by opening a terminal (Windows: *PowerShell*; Mac: *Terminal*) and typing:

```bash
git --version
python --version      # on Mac/Linux you may need: python3 --version
psql --version
```

Each command should print a version number. If one says "not found", reinstall that tool and reopen the terminal.

---

## 3. Download (clone) the project

```bash
git clone https://github.com/VarunNagalla/healthcare-sql-powerbi-dashboard.git
cd healthcare-sql-powerbi-dashboard
```

`git clone` copies the whole project to your computer; `cd` moves you into its folder.
No Git? On the GitHub page click **Code → Download ZIP**, unzip it, and open a terminal in that folder.

### What's inside

| Folder / file | What it holds |
|---|---|
| `data/generate_synthetic_data.py` | Makes the fake data |
| `sql/postgres/01_…05_*.sql` | Database tables, data-quality checks, KPI views, example questions |
| `sql/sqlserver/` | The same ideas written for Microsoft SQL Server |
| `powerbi/` | Power Query code, DAX measures, theme, and the dashboard build guide |
| `scripts/run_all.sh` | Runs steps 1–3 in one go |
| `scripts/render_previews.py` | Draws the dashboard preview pictures |
| `tests/` | Automatic checks that the code works |

---

## 4. Set up Python (one time)

A *virtual environment* keeps this project's Python packages separate from everything else.

```bash
python -m venv .venv
# Turn it on:
#   Windows PowerShell:  .venv\Scripts\Activate.ps1
#   Mac / Linux:         source .venv/bin/activate
pip install -r requirements.txt
```

You'll see `(.venv)` at the start of your terminal line when it's on.

---

## 5. Get the data

The data is generated, not downloaded:

```bash
python data/generate_synthetic_data.py
```

Output:

```
wrote     60 rows -> data/raw/providers.csv
wrote   2000 rows -> data/raw/patients.csv
wrote   5130 rows -> data/raw/encounters.csv
wrote   5131 rows -> data/raw/claims.csv
```

Open `data/raw/claims.csv` in Excel to look at it. The script always makes the **same** data
(it uses a fixed "seed"), and it deliberately adds **5 bad rows** so the quality checks have something to catch.

---

## 6. Build the database

### 6a. Create an empty database

```bash
createdb -U postgres healthcare
```

(Or open **pgAdmin**, right-click *Databases → Create → Database…*, name it `healthcare`.)

### 6b. Tell `psql` how to connect

```bash
# Mac / Linux
export PGHOST=localhost PGUSER=postgres PGDATABASE=healthcare
# Windows PowerShell
$env:PGHOST="localhost"; $env:PGUSER="postgres"; $env:PGDATABASE="healthcare"
```

`psql` will ask for your postgres password. (To stop being asked, see "pgpass" in the PostgreSQL docs — never put passwords in the project files.)

### 6c. Run the SQL files in order

**Option A — one command (Mac/Linux, or Git Bash on Windows):**

```bash
bash scripts/run_all.sh
```

**Option B — one file at a time (works everywhere):**

```bash
psql -f sql/postgres/01_schema.sql                 # creates schemas raw, dq, analytics and the raw tables
psql -f sql/postgres/02_load.sql                   # loads the 4 CSV files and prints row counts
psql -f sql/postgres/03_data_quality_checks.sql    # creates the data-quality views
psql -f sql/postgres/04_kpi_views.sql              # creates the clean star schema + KPI views
```

### 6d. Ask the database questions

```bash
psql -f sql/postgres/05_analysis_queries.sql
```

or run single queries in pgAdmin's Query Tool:

```sql
SELECT * FROM dq.check_summary;                         -- how many bad rows each rule found
SELECT * FROM analytics.kpi_claims_monthly LIMIT 5;     -- monthly paid amount, denial rate, rolling average
SELECT * FROM analytics.kpi_denial_pareto;              -- top reasons claims are denied
SELECT * FROM analytics.kpi_provider_scorecard
WHERE paid_rank_in_specialty <= 3;                      -- top 3 doctors in each specialty
```

---

## 7. How the SQL works, step by step

1. **`01_schema.sql`** creates three *schemas* (folders for tables): `raw` (data as loaded), `dq` (quality checks),
   `analytics` (clean data for reporting). The raw tables have no strict rules, so bad rows can be loaded and measured.
2. **`02_load.sql`** copies each CSV into its raw table with `\copy`.
3. **`03_data_quality_checks.sql`** creates one view per rule. Example — the duplicate check numbers each copy of a
   claim with `ROW_NUMBER()` and returns every copy after the first. `dq.check_summary` counts failures per rule.
4. **`04_kpi_views.sql`**
   - builds `dim_patient`, `dim_provider`, `dim_date` (descriptions) and `fact_claim`, `fact_encounter` (events),
     leaving out rows that failed a quality rule;
   - builds KPI views with **CTEs** (`WITH … AS`, a named step inside a query) and **window functions**
     (`LAG` = previous month, `LEAD` = next hospital stay, `RANK` = ranking, rolling `AVG … ROWS BETWEEN 2 PRECEDING` = 3-month average).
5. **`05_analysis_queries.sql`** shows example business questions answered with joins and window functions.

---

## 8. Build the Power BI dashboard (Windows)

Full detail is in [`powerbi/BUILD_PBIX.md`](powerbi/BUILD_PBIX.md) and the pages are described in
[`powerbi/README.md`](powerbi/README.md). The short version:

1. Open **Power BI Desktop → Home → Transform data → Manage Parameters** and create `PgServer` (`localhost:5432`),
   `PgDatabase` (`healthcare`), `SourceMode` (`PostgreSQL`, or `CSV` if you skipped the database) and `RepoFolder`
   (the folder you cloned into).
2. **New Source → Blank Query → Advanced Editor**, paste each file from `powerbi/power_query/`, and name the query
   after the file (`fact_claim`, `fact_encounter`, …). Click **Close & Apply**.
3. In **Model view**, connect the tables as shown in the README's *Data model* diagram.
4. Create a table called `_Measures` and paste the measures from `powerbi/dax_measures.dax`.
5. Build the four pages — **Overview, Providers, Utilization, Data Quality** — and apply `powerbi/theme.json`
   (**View → Themes → Browse for themes**).
6. Save as `powerbi/healthcare_claims_dashboard.pbix`.

No Windows? The README already shows the charts, and `python scripts/render_previews.py` (after step 6) draws them as SVG files in `images/`.

---

## 9. Check everything works

```bash
pytest -q
```

You should see `5 passed` (with the database variables from step 6b set) or `4 passed, 1 skipped` (without them).
The same checks run automatically on GitHub after every change — see the green **CI** badge on the README.

---

## 10. Common problems

| Problem | Fix |
|---|---|
| `psql: command not found` | Add PostgreSQL's `bin` folder to PATH, or use the "SQL Shell (psql)" app installed with PostgreSQL |
| `password authentication failed` | Use the password you set when installing PostgreSQL |
| `could not open file "data/raw/providers.csv"` | Run step 5 first, and run `psql` from the project's top folder |
| `bash: scripts/run_all.sh: No such file or directory` | Run the command from the project's top folder (the one with `README.md`), or use Option B |
| `python: command not found` (Mac) | Use `python3` instead of `python` |

---

## 11. Ideas to extend it

- Change `--patients 5000` in the generator and rerun everything.
- Add a new data-quality rule in `03_data_quality_checks.sql` and add it to `dq.check_summary`.
- Add a KPI view (e.g. cost per member per month) and a matching DAX measure.
