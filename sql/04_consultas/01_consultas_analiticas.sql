/*
===============================================================================
Consultas Analíticas de Negocio sobre Capa Oro (01_consultas_analiticas.sql)
===============================================================================
Propósito del script:
    Responde a las preguntas analíticas de las decisiones D1, D2 y D3 usando
    exclusivamente tablas del esquema 'gold' y extensiones OLAP (ROLLUP, CUBE)
    y funciones de ventana (LAG, RANK, DENSE_RANK, SUM/AVG OVER).
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

-- ----------------------------------------------------------------------------
-- Q1 [D1]: Resumen Anual y Trimestral de Demanda e Ingresos (ROLLUP + GROUPING)
-- ----------------------------------------------------------------------------
SELECT
    CASE WHEN GROUPING(d.year_num) = 1 THEN 'TOTAL LUSTRO (2021-2025)' ELSE CAST(d.year_num AS VARCHAR(10)) END AS anio,
    CASE
        WHEN GROUPING(d.year_num) = 1    THEN 'TODOS'
        WHEN GROUPING(d.quarter_num) = 1 THEN 'SUBTOTAL ANUAL'
        ELSE CONCAT('Q', d.quarter_num)
    END AS trimestre,
    COUNT_BIG(*) AS total_viajes,
    CAST(SUM(f.total_amount) AS DECIMAL(18,2)) AS ingresos_totales_usd,
    CAST(AVG(f.total_amount) AS DECIMAL(10,2)) AS ticket_promedio_usd,
    CAST(AVG(f.tip_amount)   AS DECIMAL(10,2)) AS propina_promedio_usd
FROM gold.fact_trips f
INNER JOIN gold.dim_date d ON f.date_key = d.date_key
WHERE d.date_key > 0
GROUP BY ROLLUP (d.year_num, d.quarter_num)
ORDER BY GROUPING(d.year_num), d.year_num, GROUPING(d.quarter_num), d.quarter_num;

-- ----------------------------------------------------------------------------
-- Q2 [D1]: Evolución Mensual con Variación MoM%, YoY% (LAG) y Promedio Móvil 3m
-- ----------------------------------------------------------------------------
SELECT
    year_month,
    total_trips,
    total_revenue_usd,
    LAG(total_trips, 1)  OVER (ORDER BY month_start_date) AS trips_mes_anterior,
    CAST(ROUND(
        100.0 * (total_trips - LAG(total_trips, 1) OVER (ORDER BY month_start_date))
        / NULLIF(LAG(total_trips, 1) OVER (ORDER BY month_start_date), 0), 2
    ) AS DECIMAL(8,2)) AS var_mom_pct,
    CAST(ROUND(
        100.0 * (total_trips - LAG(total_trips, 12) OVER (ORDER BY month_start_date))
        / NULLIF(LAG(total_trips, 12) OVER (ORDER BY month_start_date), 0), 2
    ) AS DECIMAL(8,2)) AS var_yoy_pct,
    CAST(AVG(CAST(total_trips AS FLOAT)) OVER (ORDER BY month_start_date ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS DECIMAL(12,1)) AS media_movil_3m_viajes
FROM gold.agg_monthly_trips
ORDER BY month_start_date;

-- ----------------------------------------------------------------------------
-- Q3 [D2]: Demanda por Borough x Condición Climática (CUBE)
-- ----------------------------------------------------------------------------
SELECT
    CASE WHEN GROUPING(pu.borough) = 1          THEN 'TODOS LOS BOROUGHS' ELSE pu.borough END AS borough_origen,
    CASE WHEN GROUPING(w.weather_condition) = 1 THEN 'TODO CLIMA'         ELSE w.weather_condition END AS clima,
    COUNT_BIG(*) AS total_viajes,
    CAST(SUM(f.total_amount) AS DECIMAL(18,2)) AS ingresos_usd,
    CAST(AVG(f.total_amount) AS DECIMAL(10,2)) AS ticket_promedio_usd,
    CAST(AVG(f.trip_distance_mi) AS DECIMAL(10,2)) AS distancia_prom_mi
FROM gold.fact_trips f
INNER JOIN gold.dim_zone    pu ON f.pu_zone_key = pu.zone_key
INNER JOIN gold.dim_weather w  ON f.weather_key = w.weather_key
WHERE pu.zone_key > 0 AND pu.is_known_zone = 1
GROUP BY CUBE (pu.borough, w.weather_condition)
ORDER BY GROUPING(pu.borough), ingresos_usd DESC;

-- ----------------------------------------------------------------------------
-- Q4 [D2]: Ranking Top 15 Zonas de Origen por Ingreso/Milla y Penetración (RANK)
-- ----------------------------------------------------------------------------
SELECT TOP 15
    location_id,
    borough,
    zone_name,
    total_trips,
    total_revenue_usd,
    revenue_per_mile,
    trips_per_1k_borough_pop,
    RANK() OVER (ORDER BY total_revenue_usd DESC) AS rank_ingresos_nyc,
    RANK() OVER (PARTITION BY borough ORDER BY total_trips DESC) AS rank_en_borough
FROM gold.vw_features_zonas
ORDER BY rank_ingresos_nyc;

-- ----------------------------------------------------------------------------
-- Q5 [D2]: Matriz Origen -> Destino entre Boroughs y Cuota de Mercado (SUM OVER)
-- ----------------------------------------------------------------------------
WITH corridor AS (
    SELECT
        pu.borough  AS borough_origen,
        doz.borough AS borough_destino,
        COUNT_BIG(*) AS total_viajes,
        CAST(SUM(f.total_amount) AS DECIMAL(18,2)) AS ingresos_usd,
        CAST(AVG(f.trip_distance_mi) AS DECIMAL(10,2)) AS dist_prom_mi
    FROM gold.fact_trips f
    INNER JOIN gold.dim_zone pu  ON f.pu_zone_key = pu.zone_key
    INNER JOIN gold.dim_zone doz ON f.do_zone_key = doz.zone_key
    WHERE pu.is_known_zone = 1 AND doz.is_known_zone = 1
    GROUP BY pu.borough, doz.borough
)
SELECT TOP 15
    borough_origen,
    borough_destino,
    total_viajes,
    ingresos_usd,
    dist_prom_mi,
    CAST(100.0 * total_viajes / SUM(total_viajes) OVER () AS DECIMAL(6,2)) AS cuota_viajes_pct
FROM corridor
ORDER BY total_viajes DESC;

-- ----------------------------------------------------------------------------
-- Q6 [D3]: Tasa de Propina Alta (>=15%) en Pagos con Tarjeta por Franja Horaria
-- ----------------------------------------------------------------------------
WITH tip_franja AS (
    SELECT
        CASE
            WHEN f.pickup_hour BETWEEN 0  AND 5  THEN '01_Madrugada (00-05)'
            WHEN f.pickup_hour BETWEEN 6  AND 9  THEN '02_Pico_Manana (06-09)'
            WHEN f.pickup_hour BETWEEN 10 AND 15 THEN '03_Valle (10-15)'
            WHEN f.pickup_hour BETWEEN 16 AND 19 THEN '04_Pico_Tarde (16-19)'
            ELSE '05_Noche (20-23)'
        END AS franja_horaria,
        CASE WHEN d.is_weekend = 1 OR d.is_holiday = 1 THEN 'Fin de semana / Feriado' ELSE 'Dia habil' END AS tipo_dia,
        COUNT_BIG(*) AS viajes_tarjeta,
        SUM(CAST(f.is_high_tip AS BIGINT)) AS viajes_propina_alta,
        CAST(100.0 * SUM(CAST(f.is_high_tip AS BIGINT)) / COUNT_BIG(*) AS DECIMAL(6,2)) AS tasa_propina_alta_pct,
        CAST(AVG(f.tip_amount) AS DECIMAL(10,2)) AS propina_prom_usd,
        CAST(AVG(f.total_amount) AS DECIMAL(10,2)) AS ticket_prom_usd
    FROM gold.fact_trips f
    INNER JOIN gold.dim_payment_type p ON f.payment_key = p.payment_key
    INNER JOIN gold.dim_date         d ON f.date_key    = d.date_key
    WHERE p.payment_type_id = 1
      AND d.date_key > 0
    GROUP BY
        CASE
            WHEN f.pickup_hour BETWEEN 0  AND 5  THEN '01_Madrugada (00-05)'
            WHEN f.pickup_hour BETWEEN 6  AND 9  THEN '02_Pico_Manana (06-09)'
            WHEN f.pickup_hour BETWEEN 10 AND 15 THEN '03_Valle (10-15)'
            WHEN f.pickup_hour BETWEEN 16 AND 19 THEN '04_Pico_Tarde (16-19)'
            ELSE '05_Noche (20-23)'
        END,
        CASE WHEN d.is_weekend = 1 OR d.is_holiday = 1 THEN 'Fin de semana / Feriado' ELSE 'Dia habil' END
)
SELECT
    franja_horaria,
    tipo_dia,
    viajes_tarjeta,
    viajes_propina_alta,
    tasa_propina_alta_pct,
    propina_prom_usd,
    ticket_prom_usd,
    DENSE_RANK() OVER (ORDER BY tasa_propina_alta_pct DESC) AS rank_propina_alta
FROM tip_franja
ORDER BY franja_horaria, tipo_dia;

-- ----------------------------------------------------------------------------
-- Q7 [D1/D3]: Evolución SCD Tipo 2 de Proveedores Tecnológicos y Flex Dispatch
-- ----------------------------------------------------------------------------
SELECT
    d.year_num,
    v.vendor_id,
    v.vendor_name,
    v.vendor_brand,
    v.is_current,
    COUNT_BIG(*) AS total_viajes,
    CAST(SUM(f.total_amount) AS DECIMAL(18,2)) AS ingresos_usd,
    CAST(100.0 * SUM(CAST(f.is_flex_dispatch AS BIGINT)) / COUNT_BIG(*) AS DECIMAL(6,2)) AS pct_flex_dispatch
FROM gold.fact_trips f
INNER JOIN gold.dim_date   d ON f.date_key   = d.date_key
INNER JOIN gold.dim_vendor v ON f.vendor_key = v.vendor_key
WHERE d.date_key > 0
GROUP BY d.year_num, v.vendor_id, v.vendor_name, v.vendor_brand, v.is_current
ORDER BY d.year_num, v.vendor_id;
GO
