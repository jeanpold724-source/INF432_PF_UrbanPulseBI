/*
===============================================================================
Pruebas de Calidad e Integridad: Capa Oro (03_quality_checks_gold.sql)
===============================================================================
Propósito del script:
    Verifica el modelo estrella de la capa 'gold':
      1. Cuadre exacto Silver -> Gold (filas y monto total_amount = 0.00 diff).
      2. Existencia de miembro desconocido (-1) en todas las dimensiones.
      3. Cero huérfanos referenciales entre fact_trips y sus 6 dimensiones.
      4. Verificación SCD Tipo 2 en dim_vendor (VeriFone 2021-23 / Curb 2024+).
      5. Cuadre entre gold.fact_trips y gold.agg_monthly_trips.
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

-- 1. Cuadre Silver -> Gold (Esperado: diff_filas = 0, diff_monto = 0.00)
SELECT
    (SELECT COUNT(*) FROM silver.tlc_green_trips) AS filas_plata,
    (SELECT COUNT(*) FROM gold.fact_trips)      AS filas_oro,
    (SELECT COUNT(*) FROM silver.tlc_green_trips) - (SELECT COUNT(*) FROM gold.fact_trips) AS diff_filas,
    (SELECT SUM(total_amount) FROM silver.tlc_green_trips) AS monto_plata,
    (SELECT SUM(total_amount) FROM gold.fact_trips)      AS monto_oro,
    (SELECT SUM(total_amount) FROM silver.tlc_green_trips) - (SELECT SUM(total_amount) FROM gold.fact_trips) AS diff_monto;

-- 2. Verificar miembro desconocido (-1) en las 6 dimensiones
SELECT
    (SELECT COUNT(*) FROM gold.dim_date         WHERE date_key      = -1) AS unk_date,
    (SELECT COUNT(*) FROM gold.dim_zone         WHERE zone_key      = -1) AS unk_zone,
    (SELECT COUNT(*) FROM gold.dim_weather      WHERE weather_key   = -1) AS unk_weather,
    (SELECT COUNT(*) FROM gold.dim_vendor       WHERE vendor_key    = -1) AS unk_vendor,
    (SELECT COUNT(*) FROM gold.dim_payment_type WHERE payment_key   = -1) AS unk_payment,
    (SELECT COUNT(*) FROM gold.dim_rate_code    WHERE rate_code_key = -1) AS unk_rate_code;

-- 3. Verificar integridad referencial completa (Esperado: 0 en todas las columnas)
SELECT
    SUM(CASE WHEN d.date_key      IS NULL THEN 1 ELSE 0 END) AS orf_date,
    SUM(CASE WHEN pu.zone_key     IS NULL THEN 1 ELSE 0 END) AS orf_pu_zone,
    SUM(CASE WHEN doz.zone_key    IS NULL THEN 1 ELSE 0 END) AS orf_do_zone,
    SUM(CASE WHEN w.weather_key   IS NULL THEN 1 ELSE 0 END) AS orf_weather,
    SUM(CASE WHEN v.vendor_key    IS NULL THEN 1 ELSE 0 END) AS orf_vendor,
    SUM(CASE WHEN p.payment_key   IS NULL THEN 1 ELSE 0 END) AS orf_payment,
    SUM(CASE WHEN r.rate_code_key IS NULL THEN 1 ELSE 0 END) AS orf_rate_code
FROM gold.fact_trips f
LEFT JOIN gold.dim_date         d   ON f.date_key      = d.date_key
LEFT JOIN gold.dim_zone         pu  ON f.pu_zone_key   = pu.zone_key
LEFT JOIN gold.dim_zone         doz ON f.do_zone_key   = doz.zone_key
LEFT JOIN gold.dim_weather      w   ON f.weather_key   = w.weather_key
LEFT JOIN gold.dim_vendor       v   ON f.vendor_key    = v.vendor_key
LEFT JOIN gold.dim_payment_type p   ON f.payment_key   = p.payment_key
LEFT JOIN gold.dim_rate_code    r   ON f.rate_code_key = r.rate_code_key;

-- 4. Verificar versionado SCD Tipo 2 en dim_vendor y asignación histórica en fact_trips
SELECT
    v.vendor_key, v.vendor_id, v.vendor_name, v.vendor_brand,
    v.effective_from, v.effective_to, v.is_current,
    COUNT(f.trip_key) AS viajes_asignados
FROM gold.dim_vendor v
LEFT JOIN gold.fact_trips f ON v.vendor_key = f.vendor_key
GROUP BY v.vendor_key, v.vendor_id, v.vendor_name, v.vendor_brand,
         v.effective_from, v.effective_to, v.is_current
ORDER BY v.vendor_id, v.effective_from;

-- 5. Verificar cobertura de población DCP por Borough en dim_zone
SELECT
    borough,
    COUNT(*) AS zonas,
    MAX(borough_pop_2020) AS pop_2020,
    MAX(borough_share_2020_pct) AS share_2020_pct
FROM gold.dim_zone
GROUP BY borough
ORDER BY pop_2020 DESC;

-- 6. Cuadre fact_trips vs agg_monthly_trips (Esperado: 60 meses, diff = 0)
SELECT
    (SELECT COUNT(*) FROM gold.agg_monthly_trips) AS meses_agg,
    (SELECT SUM(total_trips) FROM gold.agg_monthly_trips) - (SELECT COUNT(*) FROM gold.fact_trips) AS diff_viajes_agg,
    (SELECT SUM(total_revenue_usd) FROM gold.agg_monthly_trips) - (SELECT SUM(total_amount) FROM gold.fact_trips) AS diff_monto_agg;
GO
