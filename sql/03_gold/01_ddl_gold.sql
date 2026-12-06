/*
===============================================================================
Script DDL: Modelo Estrella Físico de la Capa Oro (01_ddl_gold.sql)
===============================================================================
Propósito del script:
    Crea el modelo dimensional (esquema estrella) en la capa 'gold':
      - 6 dimensiones conformadas con clave subrogada, miembro desconocido (-1)
        y soporte SCD Tipo 1 / SCD Tipo 2 (dim_vendor).
      - 1 tabla de hechos atómica (gold.fact_trips) con claves foráneas e
        índices analíticos.
      - 1 tabla agregada mensual (gold.agg_monthly_trips) y 3 vistas de
        extracción para minería de datos (Python lee únicamente 'gold').
      - 4 tablas de resultados ML (gold.ml_*) escritas desde Python.
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

-- Eliminar vistas y tablas dependientes en orden seguro de claves foráneas
IF OBJECT_ID('gold.vw_features_viajes_propina', 'V') IS NOT NULL DROP VIEW gold.vw_features_viajes_propina;
IF OBJECT_ID('gold.vw_features_zonas', 'V')          IS NOT NULL DROP VIEW gold.vw_features_zonas;
IF OBJECT_ID('gold.vw_series_mensual', 'V')          IS NOT NULL DROP VIEW gold.vw_series_mensual;
GO

IF OBJECT_ID('gold.ml_trip_tip_predictions', 'U') IS NOT NULL DROP TABLE gold.ml_trip_tip_predictions;
IF OBJECT_ID('gold.ml_zone_segments', 'U')        IS NOT NULL DROP TABLE gold.ml_zone_segments;
IF OBJECT_ID('gold.ml_forecast_metrics', 'U')     IS NOT NULL DROP TABLE gold.ml_forecast_metrics;
IF OBJECT_ID('gold.ml_forecast_monthly', 'U')     IS NOT NULL DROP TABLE gold.ml_forecast_monthly;
IF OBJECT_ID('gold.agg_monthly_trips', 'U')       IS NOT NULL DROP TABLE gold.agg_monthly_trips;
IF OBJECT_ID('gold.fact_trips', 'U')              IS NOT NULL DROP TABLE gold.fact_trips;
IF OBJECT_ID('gold.dim_rate_code', 'U')           IS NOT NULL DROP TABLE gold.dim_rate_code;
IF OBJECT_ID('gold.dim_payment_type', 'U')        IS NOT NULL DROP TABLE gold.dim_payment_type;
IF OBJECT_ID('gold.dim_vendor', 'U')              IS NOT NULL DROP TABLE gold.dim_vendor;
IF OBJECT_ID('gold.dim_weather', 'U')             IS NOT NULL DROP TABLE gold.dim_weather;
IF OBJECT_ID('gold.dim_zone', 'U')                IS NOT NULL DROP TABLE gold.dim_zone;
IF OBJECT_ID('gold.dim_date', 'U')                IS NOT NULL DROP TABLE gold.dim_date;
GO

-- ============================================================================
-- 1. DIMENSIÓN CALENDARIO (gold.dim_date) · Generada + Feriados US-NY (SCD1)
-- ============================================================================
CREATE TABLE gold.dim_date (
    date_key         INT           NOT NULL PRIMARY KEY, -- YYYYMMDD o -1
    full_date        DATE          NOT NULL UNIQUE,
    year_num         SMALLINT      NOT NULL,
    quarter_num      TINYINT       NOT NULL,
    quarter_label    NVARCHAR(10)  NOT NULL,
    month_num        TINYINT       NOT NULL,
    month_name_es    NVARCHAR(20)  NOT NULL,
    year_month       CHAR(7)       NOT NULL,
    month_start_date DATE          NOT NULL,
    day_of_month     TINYINT       NOT NULL,
    day_of_week      TINYINT       NOT NULL, -- 1=Lunes .. 7=Domingo (independiente de DATEFIRST)
    day_name_es      NVARCHAR(20)  NOT NULL,
    is_weekend       BIT           NOT NULL,
    is_holiday       BIT           NOT NULL,
    holiday_name     NVARCHAR(150) NOT NULL,
    holiday_type     NVARCHAR(50)  NOT NULL,
    dwh_create_date  DATETIME2     NOT NULL DEFAULT GETDATE(),
    dwh_update_date  DATETIME2     NOT NULL DEFAULT GETDATE()
);
GO

-- ============================================================================
-- 2. DIMENSIÓN ZONA CONFORMADA + POBLACIÓN DCP (gold.dim_zone) · SCD Tipo 1
-- ============================================================================
CREATE TABLE gold.dim_zone (
    zone_key                INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    location_id             INT               NOT NULL UNIQUE,
    borough                 NVARCHAR(60)      NOT NULL,
    zone_name               NVARCHAR(120)     NOT NULL,
    service_zone            NVARCHAR(60)      NOT NULL,
    is_known_zone           BIT               NOT NULL,
    borough_pop_2010        BIGINT            NOT NULL,
    borough_pop_2020        BIGINT            NOT NULL,
    borough_pop_2030_proj   BIGINT            NOT NULL,
    borough_share_2020_pct  DECIMAL(6,2)      NOT NULL,
    borough_growth_10_20_pct DECIMAL(6,2)     NOT NULL,
    dwh_create_date         DATETIME2         NOT NULL DEFAULT GETDATE(),
    dwh_update_date         DATETIME2         NOT NULL DEFAULT GETDATE()
);
GO

-- ============================================================================
-- 3. DIMENSIÓN CLIMA DIARIO NYC (gold.dim_weather) · SCD Tipo 1
-- ============================================================================
CREATE TABLE gold.dim_weather (
    weather_key        INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    weather_date       DATE              NOT NULL UNIQUE,
    temp_max_c         DECIMAL(5,2)      NOT NULL,
    temp_min_c         DECIMAL(5,2)      NOT NULL,
    temp_avg_c         DECIMAL(5,2)      NOT NULL,
    precipitation_mm   DECIMAL(7,2)      NOT NULL,
    rain_mm            DECIMAL(7,2)      NOT NULL,
    snowfall_cm        DECIMAL(7,2)      NOT NULL,
    wind_max_kmh       DECIMAL(6,2)      NOT NULL,
    weather_condition  NVARCHAR(30)      NOT NULL,
    is_adverse_weather BIT               NOT NULL,
    dwh_create_date    DATETIME2         NOT NULL DEFAULT GETDATE(),
    dwh_update_date    DATETIME2         NOT NULL DEFAULT GETDATE()
);
GO

-- ============================================================================
-- 4. DIMENSIÓN PROVEEDOR TECNOLÓGICO (gold.dim_vendor) · SCD Tipo 2
--    Captura la evolución histórica de proveedores TPEP/LPEP:
--      VendorID=2: VeriFone Inc. (2021-2023) -> Curb Mobility, LLC (2024+)
--      VendorID=6: Myle Technologies Inc (desde 2025)
-- ============================================================================
CREATE TABLE gold.dim_vendor (
    vendor_key      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    vendor_id       INT               NOT NULL,
    vendor_name     NVARCHAR(120)     NOT NULL,
    vendor_brand    NVARCHAR(60)      NOT NULL,
    effective_from  DATE              NOT NULL,
    effective_to    DATE              NOT NULL,
    is_current      BIT               NOT NULL,
    dwh_create_date DATETIME2         NOT NULL DEFAULT GETDATE(),
    dwh_update_date DATETIME2         NOT NULL DEFAULT GETDATE(),
    CONSTRAINT uq_dim_vendor_natural_hist UNIQUE (vendor_id, effective_from)
);
GO

-- ============================================================================
-- 5. DIMENSIÓN MEDIO DE PAGO (gold.dim_payment_type) · SCD Tipo 1
-- ============================================================================
CREATE TABLE gold.dim_payment_type (
    payment_key         INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    payment_type_id     INT               NOT NULL UNIQUE,
    payment_type_name   NVARCHAR(60)      NOT NULL,
    payment_type_es     NVARCHAR(60)      NOT NULL,
    is_digital_payment  BIT               NOT NULL,
    is_tip_eligible     BIT               NOT NULL,
    dwh_create_date     DATETIME2         NOT NULL DEFAULT GETDATE(),
    dwh_update_date     DATETIME2         NOT NULL DEFAULT GETDATE()
);
GO

-- ============================================================================
-- 6. DIMENSIÓN CÓDIGO DE TARIFA (gold.dim_rate_code) · SCD Tipo 1
-- ============================================================================
CREATE TABLE gold.dim_rate_code (
    rate_code_key   INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    rate_code_id    INT               NOT NULL UNIQUE,
    rate_code_name  NVARCHAR(80)      NOT NULL,
    rate_category   NVARCHAR(40)      NOT NULL,
    dwh_create_date DATETIME2         NOT NULL DEFAULT GETDATE(),
    dwh_update_date DATETIME2         NOT NULL DEFAULT GETDATE()
);
GO

-- ============================================================================
-- 7. TABLA DE HECHOS CENTRAL (gold.fact_trips) · Grano: 1 viaje limpio
-- ============================================================================
CREATE TABLE gold.fact_trips (
    trip_key              BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    trip_silver_id        BIGINT               NOT NULL,
    date_key              INT                  NOT NULL,
    pu_zone_key           INT                  NOT NULL,
    do_zone_key           INT                  NOT NULL,
    weather_key           INT                  NOT NULL,
    vendor_key            INT                  NOT NULL,
    payment_key           INT                  NOT NULL,
    rate_code_key         INT                  NOT NULL,
    pickup_datetime       DATETIME2(0)         NOT NULL,
    pickup_hour           TINYINT              NOT NULL,
    trip_type_id          TINYINT              NOT NULL,
    is_flex_dispatch      BIT                  NOT NULL,
    store_and_fwd_flag    CHAR(1)              NOT NULL,
    is_passenger_imputed  BIT                  NOT NULL,
    is_zero_distance      BIT                  NOT NULL,
    is_high_tip           BIT                  NOT NULL,
    trip_count            TINYINT              NOT NULL DEFAULT 1,
    passenger_count       TINYINT              NOT NULL,
    trip_duration_min     DECIMAL(8,2)         NOT NULL,
    trip_distance_mi      DECIMAL(10,2)        NOT NULL,
    fare_amount           DECIMAL(10,2)        NOT NULL,
    extra_amount          DECIMAL(10,2)        NOT NULL,
    mta_tax               DECIMAL(10,2)        NOT NULL,
    tip_amount            DECIMAL(10,2)        NOT NULL,
    tolls_amount          DECIMAL(10,2)        NOT NULL,
    improvement_surcharge DECIMAL(10,2)        NOT NULL,
    congestion_surcharge  DECIMAL(10,2)        NOT NULL,
    cbd_congestion_fee    DECIMAL(10,2)        NOT NULL,
    total_amount          DECIMAL(10,2)        NOT NULL,
    tip_pct               DECIMAL(8,4)         NOT NULL,
    CONSTRAINT fk_fact_trips_date      FOREIGN KEY (date_key)      REFERENCES gold.dim_date(date_key),
    CONSTRAINT fk_fact_trips_pu_zone   FOREIGN KEY (pu_zone_key)   REFERENCES gold.dim_zone(zone_key),
    CONSTRAINT fk_fact_trips_do_zone   FOREIGN KEY (do_zone_key)   REFERENCES gold.dim_zone(zone_key),
    CONSTRAINT fk_fact_trips_weather   FOREIGN KEY (weather_key)   REFERENCES gold.dim_weather(weather_key),
    CONSTRAINT fk_fact_trips_vendor    FOREIGN KEY (vendor_key)    REFERENCES gold.dim_vendor(vendor_key),
    CONSTRAINT fk_fact_trips_payment   FOREIGN KEY (payment_key)   REFERENCES gold.dim_payment_type(payment_key),
    CONSTRAINT fk_fact_trips_rate_code FOREIGN KEY (rate_code_key) REFERENCES gold.dim_rate_code(rate_code_key)
);
GO

CREATE NONCLUSTERED INDEX ix_fact_trips_date_key
    ON gold.fact_trips (date_key)
    INCLUDE (total_amount, fare_amount, tip_amount, trip_distance_mi, trip_duration_min, payment_key, is_high_tip, trip_count);

CREATE NONCLUSTERED INDEX ix_fact_trips_pu_zone
    ON gold.fact_trips (pu_zone_key)
    INCLUDE (do_zone_key, date_key, total_amount, trip_distance_mi, trip_duration_min, tip_amount, payment_key, is_high_tip, is_flex_dispatch);

CREATE NONCLUSTERED INDEX ix_fact_trips_payment_date
    ON gold.fact_trips (payment_key, date_key)
    INCLUDE (pu_zone_key, do_zone_key, weather_key, vendor_key, rate_code_key, pickup_hour, fare_amount, tip_amount, total_amount, trip_distance_mi, trip_duration_min, is_high_tip);
GO

-- ============================================================================
-- 8. TABLA PRE-AGREGADA MENSUAL (gold.agg_monthly_trips) · Serie D1
-- ============================================================================
CREATE TABLE gold.agg_monthly_trips (
    year_month              CHAR(7)       NOT NULL PRIMARY KEY,
    month_start_date        DATE          NOT NULL UNIQUE,
    year_num                SMALLINT      NOT NULL,
    month_num               TINYINT       NOT NULL,
    total_trips             INT           NOT NULL,
    total_passengers        INT           NOT NULL,
    total_revenue_usd       DECIMAL(18,2) NOT NULL,
    total_fare_usd          DECIMAL(18,2) NOT NULL,
    total_tip_usd           DECIMAL(18,2) NOT NULL,
    avg_ticket_usd          DECIMAL(10,2) NOT NULL,
    avg_distance_mi         DECIMAL(10,2) NOT NULL,
    avg_duration_min        DECIMAL(10,2) NOT NULL,
    card_trips              INT           NOT NULL,
    high_tip_card_trips     INT           NOT NULL,
    high_tip_rate_pct       DECIMAL(6,2)  NOT NULL,
    adverse_weather_days    TINYINT       NOT NULL,
    holiday_days            TINYINT       NOT NULL,
    avg_temp_c              DECIMAL(5,2)  NOT NULL,
    total_precip_mm         DECIMAL(8,2)  NOT NULL,
    dwh_create_date         DATETIME2     NOT NULL DEFAULT GETDATE()
);
GO

-- ============================================================================
-- 9. TABLAS DE RESULTADOS DE MINERÍA (escritas exclusivamente desde Python -> gold)
-- ============================================================================
CREATE TABLE gold.ml_forecast_monthly (
    forecast_id     INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    model_name      NVARCHAR(40)      NOT NULL, -- 'Prophet', 'ARIMA', 'Baseline_SeasonalNaive'
    target_metric   NVARCHAR(40)      NOT NULL, -- 'total_trips', 'total_revenue_usd'
    sample_split    NVARCHAR(20)      NOT NULL, -- 'train', 'test', 'future'
    year_month      CHAR(7)           NOT NULL,
    ds              DATE              NOT NULL,
    y_actual        DECIMAL(18,2)     NULL,
    yhat            DECIMAL(18,2)     NOT NULL,
    yhat_lower      DECIMAL(18,2)     NULL,
    yhat_upper      DECIMAL(18,2)     NULL,
    trend_component DECIMAL(18,2)     NULL,
    yearly_component DECIMAL(18,2)    NULL,
    holidays_component DECIMAL(18,2)  NULL,
    model_created_at DATETIME2        NOT NULL DEFAULT GETDATE()
);
GO

CREATE TABLE gold.ml_forecast_metrics (
    metric_id       INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    model_name      NVARCHAR(40)      NOT NULL,
    target_metric   NVARCHAR(40)      NOT NULL,
    eval_window     NVARCHAR(40)      NOT NULL, -- 'Test_2025_12m', 'Prophet_CV_rolling'
    rmse            DECIMAL(18,4)     NOT NULL,
    mae             DECIMAL(18,4)     NOT NULL,
    mape_pct        DECIMAL(10,4)     NOT NULL,
    ic95_coverage_pct DECIMAL(6,2)    NULL,
    ljung_box_pvalue DECIMAL(10,6)    NULL,
    model_order_spec NVARCHAR(120)    NULL,
    is_selected_champion BIT          NOT NULL DEFAULT 0,
    evaluated_at    DATETIME2         NOT NULL DEFAULT GETDATE()
);
GO

CREATE TABLE gold.ml_zone_segments (
    zone_segment_id          INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    zone_key                 INT               NOT NULL UNIQUE,
    location_id              INT               NOT NULL,
    borough                  NVARCHAR(60)      NOT NULL,
    zone_name                NVARCHAR(120)     NOT NULL,
    service_zone             NVARCHAR(60)      NOT NULL,
    cluster_id               TINYINT           NOT NULL,
    cluster_label            NVARCHAR(80)      NOT NULL,
    total_trips              INT               NOT NULL,
    total_revenue_usd        DECIMAL(18,2)     NOT NULL,
    avg_ticket_usd           DECIMAL(10,2)     NOT NULL,
    revenue_per_mile         DECIMAL(10,2)     NOT NULL,
    avg_distance_mi          DECIMAL(10,2)     NOT NULL,
    pct_night_trips          DECIMAL(6,2)      NOT NULL,
    pct_weekend_trips        DECIMAL(6,2)      NOT NULL,
    pct_card_trips           DECIMAL(6,2)      NOT NULL,
    pct_high_tip_card        DECIMAL(6,2)      NOT NULL,
    trips_per_1k_borough_pop DECIMAL(10,2)     NOT NULL,
    pca_x                    DECIMAL(10,4)     NULL,
    pca_y                    DECIMAL(10,4)     NULL,
    scored_at                DATETIME2         NOT NULL DEFAULT GETDATE(),
    CONSTRAINT fk_ml_zones_dim_zone FOREIGN KEY (zone_key) REFERENCES gold.dim_zone(zone_key)
);
GO

CREATE TABLE gold.ml_trip_tip_predictions (
    tip_pred_id          BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    trip_key             BIGINT               NOT NULL,
    trip_silver_id       BIGINT               NOT NULL,
    dataset_split        NVARCHAR(10)         NOT NULL, -- 'train', 'test'
    pu_borough           NVARCHAR(60)         NOT NULL,
    pu_zone_name         NVARCHAR(120)        NOT NULL,
    pickup_hour          TINYINT              NOT NULL,
    trip_distance_mi     DECIMAL(10,2)        NOT NULL,
    fare_amount          DECIMAL(10,2)        NOT NULL,
    weather_condition    NVARCHAR(30)         NOT NULL,
    rate_category        NVARCHAR(40)         NOT NULL,
    actual_high_tip      BIT                  NOT NULL,
    predicted_high_tip   BIT                  NOT NULL,
    prob_high_tip        DECIMAL(6,4)         NOT NULL,
    is_correct           BIT                  NOT NULL,
    decision_rule_path   NVARCHAR(300)        NOT NULL,
    scored_at            DATETIME2            NOT NULL DEFAULT GETDATE()
);
GO

-- ============================================================================
-- 10. VISTAS DE LECTURA PARA MINERÍA DE DATOS (solo consumen capa 'gold')
-- ============================================================================
CREATE VIEW gold.vw_series_mensual
AS
SELECT
    year_month,
    month_start_date AS ds,
    year_num,
    month_num,
    total_trips,
    total_passengers,
    total_revenue_usd,
    total_fare_usd,
    total_tip_usd,
    avg_ticket_usd,
    avg_distance_mi,
    avg_duration_min,
    card_trips,
    high_tip_card_trips,
    high_tip_rate_pct,
    adverse_weather_days,
    holiday_days,
    avg_temp_c,
    total_precip_mm
FROM gold.agg_monthly_trips;
GO

CREATE VIEW gold.vw_features_zonas
AS
SELECT
    z.zone_key,
    z.location_id,
    z.borough,
    z.zone_name,
    z.service_zone,
    z.borough_pop_2020,
    COUNT_BIG(*) AS total_trips,
    CAST(SUM(f.total_amount) AS DECIMAL(18,2)) AS total_revenue_usd,
    CAST(AVG(f.total_amount) AS DECIMAL(10,2)) AS avg_ticket_usd,
    CAST(ISNULL(SUM(f.total_amount) / NULLIF(SUM(f.trip_distance_mi), 0), 0.00) AS DECIMAL(10,2)) AS revenue_per_mile,
    CAST(AVG(f.trip_distance_mi) AS DECIMAL(10,2)) AS avg_distance_mi,
    CAST(AVG(f.trip_duration_min) AS DECIMAL(10,2)) AS avg_duration_min,
    CAST(100.0 * SUM(CASE WHEN d.is_weekend = 1 THEN 1 ELSE 0 END) / COUNT_BIG(*) AS DECIMAL(6,2)) AS pct_weekend_trips,
    CAST(100.0 * SUM(CASE WHEN f.pickup_hour >= 20 OR f.pickup_hour <= 5 THEN 1 ELSE 0 END) / COUNT_BIG(*) AS DECIMAL(6,2)) AS pct_night_trips,
    CAST(100.0 * SUM(CASE WHEN f.pickup_hour BETWEEN 7 AND 9 OR f.pickup_hour BETWEEN 17 AND 19 THEN 1 ELSE 0 END) / COUNT_BIG(*) AS DECIMAL(6,2)) AS pct_rush_hour_trips,
    CAST(100.0 * SUM(CASE WHEN p.payment_type_id = 1 THEN 1 ELSE 0 END) / COUNT_BIG(*) AS DECIMAL(6,2)) AS pct_card_trips,
    CAST(ISNULL(100.0 * SUM(CASE WHEN p.payment_type_id = 1 AND f.is_high_tip = 1 THEN 1 ELSE 0 END)
         / NULLIF(SUM(CASE WHEN p.payment_type_id = 1 THEN 1 ELSE 0 END), 0), 0.00) AS DECIMAL(6,2)) AS pct_high_tip_card,
    CAST(100.0 * SUM(CASE WHEN w.is_adverse_weather = 1 THEN 1 ELSE 0 END) / COUNT_BIG(*) AS DECIMAL(6,2)) AS pct_adverse_weather_trips,
    CAST(100.0 * SUM(CASE WHEN f.is_flex_dispatch = 1 THEN 1 ELSE 0 END) / COUNT_BIG(*) AS DECIMAL(6,2)) AS pct_flex_dispatch,
    CAST(ISNULL((COUNT_BIG(*) * 1000.0) / NULLIF(z.borough_pop_2020, 0), 0.00) AS DECIMAL(10,2)) AS trips_per_1k_borough_pop
FROM gold.fact_trips f
INNER JOIN gold.dim_zone         z ON f.pu_zone_key = z.zone_key
INNER JOIN gold.dim_date         d ON f.date_key    = d.date_key
INNER JOIN gold.dim_weather      w ON f.weather_key = w.weather_key
INNER JOIN gold.dim_payment_type p ON f.payment_key = p.payment_key
WHERE z.zone_key > 0
  AND z.is_known_zone = 1
GROUP BY
    z.zone_key, z.location_id, z.borough, z.zone_name, z.service_zone, z.borough_pop_2020;
GO

CREATE VIEW gold.vw_features_viajes_propina
AS
SELECT
    f.trip_key,
    f.trip_silver_id,
    d.year_num,
    d.month_num,
    d.day_of_week,
    d.is_weekend,
    d.is_holiday,
    f.pickup_hour,
    pu.borough       AS pu_borough,
    pu.zone_name     AS pu_zone_name,
    pu.service_zone  AS pu_service_zone,
    doz.borough      AS do_borough,
    CASE WHEN pu.borough <> doz.borough THEN 1 ELSE 0 END AS is_cross_borough,
    w.weather_condition,
    w.is_adverse_weather,
    w.temp_avg_c,
    r.rate_code_id,
    r.rate_category,
    v.vendor_id,
    f.trip_type_id,
    f.passenger_count,
    f.trip_distance_mi,
    f.trip_duration_min,
    f.fare_amount,
    f.extra_amount,
    f.tolls_amount,
    f.congestion_surcharge,
    f.cbd_congestion_fee,
    f.tip_pct,
    f.is_high_tip
FROM gold.fact_trips f
INNER JOIN gold.dim_payment_type p   ON f.payment_key   = p.payment_key
INNER JOIN gold.dim_date         d   ON f.date_key      = d.date_key
INNER JOIN gold.dim_zone         pu  ON f.pu_zone_key   = pu.zone_key
INNER JOIN gold.dim_zone         doz ON f.do_zone_key   = doz.zone_key
INNER JOIN gold.dim_weather      w   ON f.weather_key   = w.weather_key
INNER JOIN gold.dim_rate_code    r   ON f.rate_code_key = r.rate_code_key
INNER JOIN gold.dim_vendor       v   ON f.vendor_key    = v.vendor_key
WHERE p.payment_type_id = 1
  AND f.fare_amount > 0
  AND f.date_key > 0;
GO

PRINT '>> Modelo estrella, vistas ML y tablas gold creadas correctamente.';
GO
