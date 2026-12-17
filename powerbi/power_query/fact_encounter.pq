// fact_encounter : encounters with length of stay; rows with discharge < admit are excluded.
let
    Source   = PostgreSQL.Database(PgServer, PgDatabase),
    View     = Source{[Schema = "analytics", Item = "fact_encounter"]}[Data],
    Typed    = Table.TransformColumnTypes(View, {
                 {"admit_date", type date}, {"discharge_date", type date},
                 {"length_of_stay_days", Int64.Type}}),
    // Banding for the "Length of stay" slicer
    LosBand  = Table.AddColumn(Typed, "los_band", each
                 if [encounter_type] <> "Inpatient" then "N/A (not inpatient)"
                 else if [length_of_stay_days] <= 2 then "1-2 days"
                 else if [length_of_stay_days] <= 5 then "3-5 days"
                 else "6+ days", type text)
in
    LosBand
