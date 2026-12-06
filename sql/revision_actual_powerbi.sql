USE INF432_DW_GreenTaxi;
GO
-- Consultas de solo lectura para contrastar el corte cargado en Power BI.
SELECT COUNT_BIG(*) AS viajes, SUM(total_amount) AS ingresos_usd,
       SUM(total_amount) / NULLIF(COUNT_BIG(*), 0) AS ingreso_promedio_usd
FROM gold.fact_trips;

SELECT model_name, target_metric, COUNT(*) AS meses,
       100.0 * AVG(ABS(CONVERT(float, y_actual-yhat) /
                       NULLIF(CONVERT(float, y_actual), 0))) AS mape_recalculado_pct
FROM gold.ml_forecast_monthly
WHERE sample_split = 'test'
GROUP BY model_name, target_metric
ORDER BY target_metric, model_name;

SELECT model_name, target_metric, mape_pct, rmse
FROM gold.ml_forecast_metrics
WHERE eval_window = 'Test_2025_12m'
ORDER BY target_metric, model_name;

SELECT cluster_label, COUNT(*) AS zonas, SUM(total_trips) AS viajes
FROM gold.ml_zone_segments GROUP BY cluster_label ORDER BY cluster_label;

SELECT actual_high_tip, predicted_high_tip, COUNT_BIG(*) AS casos
FROM gold.ml_trip_tip_predictions WHERE dataset_split = 'test'
GROUP BY actual_high_tip, predicted_high_tip ORDER BY actual_high_tip, predicted_high_tip;

SELECT COUNT_BIG(*) AS casos,
       SUM(CONVERT(bigint, is_correct)) AS aciertos,
       100.0 * SUM(CONVERT(bigint, is_correct)) / COUNT_BIG(*) AS exactitud_pct,
       100.0 * SUM(CONVERT(bigint, actual_high_tip)) / COUNT_BIG(*) AS clase_alta_pct,
       SUM(CASE WHEN CONVERT(int,is_correct) <>
           CASE WHEN actual_high_tip = predicted_high_tip THEN 1 ELSE 0 END
           THEN 1 ELSE 0 END) AS indicadores_inconsistentes
FROM gold.ml_trip_tip_predictions WHERE dataset_split = 'test';

WITH grupos AS (
  SELECT prob_high_tip, SUM(CONVERT(bigint,actual_high_tip)) AS positivos,
         SUM(CONVERT(bigint,1-CONVERT(int,actual_high_tip))) AS negativos
  FROM gold.ml_trip_tip_predictions WHERE dataset_split='test'
  GROUP BY prob_high_tip
), rangos AS (
  SELECT positivos, negativos,
         COALESCE(SUM(negativos) OVER (ORDER BY prob_high_tip ROWS BETWEEN
                  UNBOUNDED PRECEDING AND 1 PRECEDING),0) AS negativos_inferiores
  FROM grupos
)
SELECT SUM(CONVERT(float,positivos)*(negativos_inferiores+0.5*negativos)) /
       NULLIF(CONVERT(float,SUM(positivos))*SUM(negativos),0) AS auc
FROM rangos;

SELECT dataset_split, COUNT_BIG(*) AS casos,
       SUM(CONVERT(bigint, actual_high_tip)) AS casos_reales_altos
FROM gold.ml_trip_tip_predictions
GROUP BY dataset_split;

SELECT TOP (8) decision_rule_path, COUNT_BIG(*) AS casos,
       AVG(CONVERT(float, actual_high_tip)) AS proporcion_real_alta,
       AVG(CONVERT(float, prob_high_tip)) AS probabilidad_estimada,
       MIN(CONVERT(int, predicted_high_tip)) AS prediccion_min,
       MAX(CONVERT(int, predicted_high_tip)) AS prediccion_max
FROM gold.ml_trip_tip_predictions
WHERE dataset_split = 'test'
GROUP BY decision_rule_path
ORDER BY COUNT_BIG(*) DESC, decision_rule_path;

SELECT cluster_label, COUNT(*) AS zonas, SUM(total_trips) AS viajes,
       SUM(total_revenue_usd) / NULLIF(SUM(CONVERT(bigint,total_trips)),0) AS ticket_usd,
       SUM(total_revenue_usd) / NULLIF(SUM(avg_distance_mi*total_trips),0) AS usd_por_milla,
       SUM(avg_distance_mi*total_trips) / NULLIF(SUM(CONVERT(bigint,total_trips)),0) AS millas_por_viaje,
       SUM(pct_card_trips*total_trips) / NULLIF(SUM(CONVERT(bigint,total_trips)),0) AS pct_tarjeta,
       AVG(trips_per_1k_borough_pop) AS viajes_por_mil_promedio_zonal
FROM gold.ml_zone_segments
GROUP BY cluster_label
ORDER BY cluster_label;
