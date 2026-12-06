USE INF432_DW_GreenTaxi;
GO
SET NOCOUNT ON;

SELECT TOP (36) batch_run_id, layer_name, table_name, rows_read, rows_rejected,
       rows_loaded, source_amount_sum, target_amount_sum, status
FROM etl.dwh_load_log
ORDER BY log_id DESC;

DECLARE @bronce BIGINT = (SELECT COUNT_BIG(*) FROM bronze.tlc_green_trips);
DECLARE @plata BIGINT = (SELECT COUNT_BIG(*) FROM silver.tlc_green_trips);
DECLARE @oro BIGINT = (SELECT COUNT_BIG(*) FROM gold.fact_trips);
DECLARE @meses INT = (SELECT COUNT(*) FROM gold.agg_monthly_trips);

SELECT @bronce AS viajes_bronce, @plata AS viajes_plata,
       @oro AS viajes_oro, @meses AS meses;
IF @bronce <> 3947810 OR @plata <> 3905829 OR @oro <> @plata OR @meses <> 60
    THROW 51003, N'Los conteos difieren del corte histórico documentado. Revise la bitácora.', 1;

SELECT target_metric, model_name, mape_pct, rmse
FROM gold.ml_forecast_metrics
WHERE eval_window = 'Test_2025_12m'
ORDER BY target_metric, mape_pct;

SELECT cluster_label, COUNT(*) AS zonas, SUM(total_trips) AS viajes
FROM gold.ml_zone_segments
GROUP BY cluster_label
ORDER BY cluster_label;

DECLARE @prueba BIGINT, @aciertos BIGINT, @propinas_altas BIGINT;

SELECT @prueba = COUNT_BIG(*),
       @aciertos = SUM(CONVERT(bigint, is_correct)),
       @propinas_altas = SUM(CONVERT(bigint, actual_high_tip))
FROM gold.ml_trip_tip_predictions
WHERE dataset_split = 'test';

SELECT @prueba AS casos_prueba, @aciertos AS aciertos,
       100.0 * @aciertos / NULLIF(@prueba, 0) AS exactitud_pct,
       100.0 * CASE WHEN @propinas_altas >= @prueba - @propinas_altas
                    THEN @propinas_altas ELSE @prueba - @propinas_altas END
           / NULLIF(@prueba, 0) AS referencia_mayoritaria_pct;

IF (SELECT COUNT(*) FROM gold.ml_forecast_metrics WHERE eval_window = 'Test_2025_12m') <> 6
   OR (SELECT COUNT(*) FROM gold.ml_zone_segments) <> 243
   OR @prueba = 0
   OR NOT EXISTS (SELECT 1 FROM gold.ml_trip_tip_predictions WHERE dataset_split = 'train')
    THROW 51004, N'Faltan resultados de minería. Ejecute los cuatro notebooks y revise las salidas.', 1;

IF EXISTS (
    SELECT 1 FROM gold.ml_trip_tip_predictions
    WHERE dataset_split = 'test'
      AND CONVERT(int, is_correct) <>
          CASE WHEN actual_high_tip = predicted_high_tip THEN 1 ELSE 0 END
)
    THROW 51005, N'El indicador de acierto no coincide con las clases real y predicha.', 1;
GO
