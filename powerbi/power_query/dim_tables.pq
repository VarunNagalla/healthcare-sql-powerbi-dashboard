// dim_patient
let
    Source = PostgreSQL.Database(PgServer, PgDatabase),
    View   = Source{[Schema = "analytics", Item = "dim_patient"]}[Data],
    Typed  = Table.TransformColumnTypes(View, {{"birth_date", type date}, {"enrollment_date", type date},
                                               {"age_at_period_end", Int64.Type}})
in
    Typed

// dim_provider  (blank NPI shown as "Unknown" so it is visible in visuals)
let
    Source = PostgreSQL.Database(PgServer, PgDatabase),
    View   = Source{[Schema = "analytics", Item = "dim_provider"]}[Data],
    NpiFix = Table.ReplaceValue(View, null, "Unknown", Replacer.ReplaceValue, {"npi"})
in
    NpiFix

// dim_date  (mark as date table on [date_key] after load)
let
    Source = PostgreSQL.Database(PgServer, PgDatabase),
    View   = Source{[Schema = "analytics", Item = "dim_date"]}[Data],
    Typed  = Table.TransformColumnTypes(View, {{"date_key", type date}, {"month_start", type date}})
in
    Typed

// dq_check_summary  (feeds the Data Quality page)
let
    Source = PostgreSQL.Database(PgServer, PgDatabase),
    View   = Source{[Schema = "dq", Item = "check_summary"]}[Data]
in
    View
