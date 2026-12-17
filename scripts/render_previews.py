"""Render static dashboard previews (SVG) from the exported KPI views (exports/*.csv).

These SVG previews are produced with matplotlib so the README can show the
report layout without Power BI installed. The interactive report is built in
Power BI Desktop by following powerbi/BUILD_PBIX.md. All data is synthetic.

    python scripts/render_previews.py
"""
from pathlib import Path

import matplotlib.pyplot as plt
import matplotlib.ticker as mt
import pandas as pd

EXP, IMG = Path("exports"), Path("images")
IMG.mkdir(exist_ok=True)

BLUE, ORANGE, GRAY = "#257de0", "#f47230", "#9a9a9a"
INK, INK2, SURFACE, GRID = "#191919", "#666666", "#ffffff", "#e6e6e6"
plt.rcParams.update({"svg.fonttype": "none", "svg.hashsalt": "fixed",
    "font.family": "DejaVu Sans", "font.size": 10, "text.color": INK,
    "axes.edgecolor": GRID, "axes.labelcolor": INK2, "xtick.color": INK2, "ytick.color": INK2,
    "axes.spines.top": False, "axes.spines.right": False, "axes.grid": True,
    "grid.color": GRID, "grid.linewidth": 0.8, "axes.axisbelow": True,
    "axes.titlesize": 12, "axes.titleweight": "bold", "axes.titlelocation": "left",
})
money = mt.FuncFormatter(lambda v, _: f"${v/1e6:.1f}M" if abs(v) >= 1e6 else f"${v/1e3:.0f}K")


def tile(ax, label, value):
    ax.axis("off")
    ax.add_patch(plt.Rectangle((0, 0), 1, 1, transform=ax.transAxes, fc="#f4f7fb", ec=GRID, lw=1))
    ax.text(0.06, 0.62, value, fontsize=22, fontweight="bold", transform=ax.transAxes)
    ax.text(0.06, 0.24, label, fontsize=10, color=INK2, transform=ax.transAxes)


def footer(fig):
    fig.text(0.01, 0.008, "Synthetic data only. Static preview rendered with Python from the "
             "analytics.* SQL views; build the .pbix with powerbi/BUILD_PBIX.md.",
             fontsize=8.5, color=INK2)


def overview():
    m = pd.read_csv(EXP / "kpi_claims_monthly.csv", parse_dates=["month_start"])
    pr = pd.read_csv(EXP / "kpi_provider_scorecard.csv")
    dn = pd.read_csv(EXP / "kpi_denial_pareto.csv")
    ut = pd.read_csv(EXP / "kpi_utilization_by_payer.csv")
    rd = pd.read_csv(EXP / "kpi_readmissions.csv")

    fig = plt.figure(figsize=(16, 9.6), dpi=110, facecolor=SURFACE)
    gs = fig.add_gridspec(3, 5, height_ratios=[0.5, 2, 2], hspace=0.42, wspace=0.55,
                          left=0.09, right=0.98, top=0.90, bottom=0.07)
    fig.text(0.09, 0.955, "Healthcare Claims & Utilization Dashboard", fontsize=18, fontweight="bold")
    fig.text(0.09, 0.925, "Service dates Jan 2024 – Dec 2025  ·  synthetic patients, providers, encounters, claims",
             fontsize=10, color=INK2)

    paid_total = m.paid_amount.sum()
    claims = m.claim_count.sum()
    denial = (m.denial_rate * m.claim_count).sum() / claims
    readmit = rd.is_30d_readmit.mean()
    days = (m.avg_days_to_payment * m.claim_count).sum() / claims
    for i, (lab, val) in enumerate([("Total paid", f"${paid_total/1e6:.2f}M"), ("Claims", f"{claims:,}"),
                                    ("Denial rate", f"{denial:.1%}"), ("Avg days to payment", f"{days:.1f}"),
                                    ("30-day readmission rate", f"{readmit:.1%}")]):
        tile(fig.add_subplot(gs[0, i]), lab, val)

    ax = fig.add_subplot(gs[1, :3])
    ax.plot(m.month_start, m.paid_amount, color=GRAY, lw=1.5, label="Paid per month")
    ax.plot(m.month_start, m.paid_rolling_3m_avg, color=BLUE, lw=2.2, label="3-month rolling average")
    ax.yaxis.set_major_formatter(money)
    ax.set_title("Paid amount by service month")
    ax.legend(frameon=False, loc="upper left", fontsize=9)

    ax = fig.add_subplot(gs[1, 3:])
    dn = dn.sort_values("denied_claims")
    ax.barh(dn.denial_reason.str.replace(" ", "\n", n=1), dn.denied_claims, color=ORANGE, height=0.6)
    for y, v in enumerate(dn.denied_claims):
        ax.text(v + 1, y, str(v), va="center", fontsize=9, color=INK2)
    ax.set_title("Denied claims by reason")
    ax.grid(axis="y", visible=False)

    ax = fig.add_subplot(gs[2, :2])
    top = pr.nsmallest(10, "paid_rank_overall").sort_values("paid_amount")
    ax.barh(top.provider_name + "\n" + top.specialty, top.paid_amount, color=BLUE, height=0.6)
    ax.tick_params(axis="y", labelsize=8)
    ax.xaxis.set_major_formatter(money)
    ax.set_title("Top 10 providers by paid amount")
    ax.grid(axis="y", visible=False)

    ax = fig.add_subplot(gs[2, 2:4])
    piv = ut.pivot(index="payer_type", columns="encounter_type", values="encounters_per_1000").fillna(0)
    piv = piv.loc[["Commercial", "Medicare", "Medicaid", "Self-Pay"]]
    order = ["Outpatient", "Emergency", "Telehealth", "Inpatient"]
    colors = [BLUE, ORANGE, "#00b894", "#6a4ce2"]
    x = range(len(piv))
    w = 0.2
    for k, (col, c) in enumerate(zip(order, colors)):
        ax.bar([i + (k - 1.5) * w for i in x], piv[col], width=w * 0.9, color=c, label=col)
    ax.set_xticks(list(x), piv.index)
    ax.set_title("Encounters per 1,000 members by payer")
    ax.legend(frameon=False, ncol=4, fontsize=8.5, loc="upper center", bbox_to_anchor=(0.5, -0.1))
    ax.grid(axis="x", visible=False)

    ax = fig.add_subplot(gs[2, 4])
    ax.plot(m.month_start, m.denial_rate, color=ORANGE, lw=2)
    ax.yaxis.set_major_formatter(mt.PercentFormatter(1.0, decimals=0))
    ax.set_ylim(0, max(0.2, m.denial_rate.max() * 1.2))
    ax.set_title("Denial rate trend")
    import matplotlib.dates as md
    ax.xaxis.set_major_locator(md.MonthLocator(bymonth=[1, 7]))
    ax.xaxis.set_major_formatter(md.DateFormatter("%b\n%Y"))
    ax.tick_params(axis="x", labelsize=8)

    footer(fig)
    fig.savefig(IMG / "dashboard_overview.svg", facecolor=SURFACE)
    plt.close(fig)


def data_quality():
    dq = pd.read_csv(EXP / "check_summary.csv")
    fig, ax = plt.subplots(figsize=(11, 4.6), dpi=110, facecolor=SURFACE)
    fig.subplots_adjust(left=0.27, right=0.95, top=0.80, bottom=0.17)
    fig.text(0.02, 0.92, "Data Quality Scorecard", fontsize=16, fontweight="bold")
    fig.text(0.02, 0.86, "Rows failing each rule in dq.check_summary (defects were injected on purpose by the generator)",
             fontsize=9.5, color=INK2)
    dq = dq.iloc[::-1]
    labels = dq.check_name + "  (" + dq.dimension + ")"
    ax.barh(labels, dq.failed_rows, color=[ORANGE if v else GRAY for v in dq.failed_rows], height=0.55)
    for y, v in enumerate(dq.failed_rows):
        ax.text(v + 0.03, y, "PASS" if v == 0 else f"{v} row(s) flagged", va="center", fontsize=9, color=INK2)
    ax.set_xlim(0, max(dq.failed_rows.max(), 1) * 1.6)
    ax.xaxis.set_major_locator(mt.MaxNLocator(integer=True))
    ax.set_xlabel("Failed rows")
    ax.grid(axis="y", visible=False)
    footer(fig)
    fig.savefig(IMG / "data_quality.svg", facecolor=SURFACE)
    plt.close(fig)


def data_model():
    fig, ax = plt.subplots(figsize=(11, 6.4), dpi=110, facecolor=SURFACE)
    ax.set_xlim(0, 11.2); ax.set_ylim(0, 6.4); ax.axis("off")
    fig.text(0.02, 0.95, "Power BI data model (star schema)", fontsize=16, fontweight="bold")

    def box(x, y, title, cols, fact=False):
        h = 0.42 + 0.27 * len(cols)
        ax.add_patch(plt.Rectangle((x, y - h), 2.9, h, fc="#eaf2fc" if fact else "#f6f6f6",
                                   ec=BLUE if fact else GRAY, lw=1.6))
        ax.text(x + 0.12, y - 0.28, title, fontweight="bold", fontsize=11)
        for i, c in enumerate(cols):
            ax.text(x + 0.15, y - 0.62 - 0.27 * i, c, fontsize=9, color=INK2, family="DejaVu Sans Mono")
        return (x, y, h)

    box(0.3, 6.0, "dim_patient", ["patient_id (PK)", "gender", "age_band", "payer_type", "zip3"])
    box(0.3, 2.9, "dim_date", ["date_key (PK)", "year / quarter", "month_label", "month_start"])
    box(4.5, 6.0, "fact_encounter", ["encounter_id (PK)", "patient_id (FK)", "provider_id (FK)",
                                     "admit_date (FK)", "encounter_type", "length_of_stay_days"], fact=True)
    box(4.5, 2.9, "fact_claim", ["claim_id (PK)", "encounter_id (FK)", "service_date (FK)",
                                 "billed / allowed / paid", "claim_status", "days_to_payment"], fact=True)
    box(8.0, 6.0, "dim_provider", ["provider_id (PK)", "npi", "specialty", "facility_name", "network_status"])

    def link(x1, y1, x2, y2, label):
        ax.annotate("", xy=(x2, y2), xytext=(x1, y1),
                    arrowprops=dict(arrowstyle="-", color=INK2, lw=1.2))
        ax.text((x1 + x2) / 2, (y1 + y2) / 2 + 0.08, label, fontsize=8.5, color=INK2, ha="center")

    link(3.2, 5.0, 4.5, 5.0, "1 : *")
    link(8.0, 5.0, 7.4, 5.0, "1 : *")
    link(3.2, 2.0, 4.5, 2.0, "1 : *")
    link(5.95, 3.88, 5.95, 2.9, "1 : *  (encounter_id)")
    ax.text(0.3, 0.1, "Single-direction filters from dimensions to facts. dim_date relates to fact_claim[service_date];\n"
            "fact_encounter[admit_date] uses an inactive relationship enabled with USERELATIONSHIP in DAX.",
            fontsize=8.5, color=INK2)
    fig.savefig(IMG / "data_model.svg", facecolor=SURFACE)
    plt.close(fig)


if __name__ == "__main__":
    overview(); data_quality(); data_model()
    print("wrote images/dashboard_overview.svg, images/data_quality.svg, images/data_model.svg")
