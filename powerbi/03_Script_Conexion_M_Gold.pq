// ============================================================================
// Plantilla de Conexión Power Query (M) — Exclusivamente Capa Oro (gold)
// Servidor: .\SQLEXPRESS | Base de datos: INF432_DW_GreenTaxi
// Usar en Power BI Desktop: Obtener datos -> Consulta en blanco -> Editor avanzado
// ============================================================================
let
    Origen = Sql.Databases(".\SQLEXPRESS"),
    BD = Origen{[Name="INF432_DW_GreenTaxi"]}[Data],
    SoloCapaOro = Table.SelectRows(
        BD,
        each [Schema] = "gold" and (
            [Name] = "fact_trips" or
            [Name] = "dim_date" or
            [Name] = "dim_zone" or
            [Name] = "dim_weather" or
            [Name] = "dim_vendor" or
            [Name] = "dim_payment_type" or
            [Name] = "dim_rate_code" or
            [Name] = "agg_monthly_trips" or
            [Name] = "ml_forecast_monthly" or
            [Name] = "ml_forecast_metrics" or
            [Name] = "ml_zone_segments" or
            [Name] = "ml_trip_tip_predictions"
        )
    )
in
    SoloCapaOro
