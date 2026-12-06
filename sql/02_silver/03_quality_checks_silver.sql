/*
===============================================================================
Pruebas de Calidad: Capa Plata (03_quality_checks_silver.sql)
===============================================================================
Propósito del script:
    Verifica la calidad, consistencia, integridad y cuadre de cifras de control
    de las 5 tablas de la capa 'silver'. Todas las pruebas de anomalías deben
    devolver 0 filas.
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

-- 1. Cuadre completo de filas y montos Bronce = Plata + Rechazos (Esperado: dif = 0)
SELECT
    (SELECT COUNT(*) FROM bronze.tlc_green_trips) AS filas_bronce,
    (SELECT COUNT(*) FROM silver.tlc_green_trips) AS filas_plata,
    (SELECT COUNT(*) FROM etl.dwh_rejected_rows WHERE source_table = 'bronze.tlc_green_trips') AS filas_rechazadas,
    (SELECT COUNT(*) FROM bronze.tlc_green_trips)
      - (SELECT COUNT(*) FROM silver.tlc_green_trips)
      - (SELECT COUNT(*) FROM etl.dwh_rejected_rows WHERE source_table = 'bronze.tlc_green_trips') AS diff_filas,
    (SELECT SUM(total_amount) FROM bronze.tlc_green_trips) AS monto_bronce,
    (SELECT SUM(total_amount) FROM silver.tlc_green_trips) AS monto_plata,
    (SELECT ISNULL(SUM(rejected_amount), 0) FROM etl.dwh_rejected_rows WHERE source_table = 'bronze.tlc_green_trips') AS monto_rechazado,
    (SELECT SUM(total_amount) FROM bronze.tlc_green_trips)
      - (SELECT SUM(total_amount) FROM silver.tlc_green_trips)
      - (SELECT ISNULL(SUM(rejected_amount), 0) FROM etl.dwh_rejected_rows WHERE source_table = 'bronze.tlc_green_trips') AS diff_monto;

-- 2. Verificar fechas fuera de rango en Plata (Esperado: 0 filas)
SELECT COUNT(*) AS fechas_fuera_rango
FROM silver.tlc_green_trips
WHERE pickup_datetime < '2021-01-01' OR pickup_datetime >= '2026-01-01';

-- 3. Verificar duraciones <= 0 o > 720 min en Plata (Esperado: 0 filas)
SELECT COUNT(*) AS duraciones_invalidas
FROM silver.tlc_green_trips
WHERE dropoff_datetime <= pickup_datetime OR trip_duration_min > 720.00;

-- 4. Verificar tarifas o montos <= 0 en Plata (Esperado: 0 filas)
SELECT COUNT(*) AS montos_invalidos
FROM silver.tlc_green_trips
WHERE fare_amount <= 0 OR total_amount <= 0;

-- 5. Verificar distancias < 0 o > 200 millas en Plata (Esperado: 0 filas)
SELECT COUNT(*) AS distancias_invalidas
FROM silver.tlc_green_trips
WHERE trip_distance_mi < 0 OR trip_distance_mi > 200.00;

-- 6. Verificar zonas nulas o con espacios en silver.tlc_taxi_zones (Esperado: 0 filas)
SELECT *
FROM silver.tlc_taxi_zones
WHERE borough != TRIM(borough) OR zone_name != TRIM(zone_name) OR service_zone != TRIM(service_zone);

-- 7. Verificar duplicados de fecha en clima y feriados (Esperado: 0 filas)
SELECT weather_date, COUNT(*) AS cnt FROM silver.openmeteo_nyc_weather GROUP BY weather_date HAVING COUNT(*) > 1;
SELECT holiday_date, COUNT(*) AS cnt FROM silver.nager_us_holidays     GROUP BY holiday_date HAVING COUNT(*) > 1;

-- 8. Resumen de rechazos por regla en cuarentena
SELECT source_table, rule_code, MAX(rule_description) AS descripcion, COUNT(*) AS filas_rechazadas, SUM(rejected_amount) AS monto_rechazado_usd
FROM etl.dwh_rejected_rows
GROUP BY source_table, rule_code
ORDER BY source_table, filas_rechazadas DESC;
GO
