// fact_claim : imports the DQ-filtered claims view and enforces types.
let
    FromPostgres = () =>
        let
            Source = PostgreSQL.Database(PgServer, PgDatabase),
            View   = Source{[Schema = "analytics", Item = "fact_claim"]}[Data]
        in
            View,
    FromCsv = () =>
        let
            Raw      = Csv.Document(File.Contents(RepoFolder & "\data\raw\claims.csv"),
                                    [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
            Promoted = Table.PromoteHeaders(Raw, [PromoteAllScalars = true]),
            // Mirrors the SQL view: one row per claim_id, no negative paid (orphan check is done in SQL)
            Dedup    = Table.Distinct(Promoted, {"claim_id"}),
            NonNeg   = Table.SelectRows(Dedup, each Number.From([paid_amount]) >= 0)
        in
            NonNeg,
    Source  = if SourceMode = "CSV" then FromCsv() else FromPostgres(),
    Typed   = Table.TransformColumnTypes(Source, {
                {"claim_id", type text}, {"encounter_id", type text}, {"patient_id", type text},
                {"provider_id", type text}, {"payer_type", type text},
                {"service_date", type date}, {"submitted_date", type date}, {"paid_date", type date},
                {"billed_amount", Currency.Type}, {"allowed_amount", Currency.Type},
                {"paid_amount", Currency.Type}, {"claim_status", type text}, {"denial_reason", type text}}),
    // days_to_payment exists in the SQL view; derive it in CSV mode
    WithDays = if Table.HasColumns(Typed, "days_to_payment") then Typed
               else Table.AddColumn(Typed, "days_to_payment",
                    each if [paid_date] = null then null else Duration.Days([paid_date] - [submitted_date]),
                    Int64.Type),
    StatusClean = Table.TransformColumns(WithDays, {{"claim_status", Text.Proper, type text}})
in
    StatusClean
