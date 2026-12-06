/*
===============================================================================
Procedimiento almacenado: Cargar la Capa Oro (02_proc_load_gold.sql)
===============================================================================
Propósito del script:
    Construye y actualiza de forma idempotente el modelo estrella en 'gold':
      - Miembro desconocido (-1) en todas las dimensiones.
      - Carga SCD Tipo 1 mediante MERGE en dim_date, dim_zone, dim_weather,
        dim_payment_type y dim_rate_code.
      - Carga SCD Tipo 2 histórica en dim_vendor (VeriFone -> Curb Mobility).
      - Poblamiento completo de gold.fact_trips y gold.agg_monthly_trips con
        registro de cifras de control en etl.dwh_load_log.

Ejemplo de uso (idempotente; puede ejecutarse dos veces seguidas):
    EXEC gold.load_gold;
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

CREATE OR ALTER PROCEDURE gold.load_gold
    @batch_run_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @batch_run_id IS NULL SET @batch_run_id = NEWID();

    DECLARE @batch_start DATETIME2 = SYSDATETIME();
    DECLARE @t_start     DATETIME2;
    DECLARE @rows_read   BIGINT;
    DECLARE @rows_loaded BIGINT;
    DECLARE @src_sum     DECIMAL(18,2);
    DECLARE @tgt_sum     DECIMAL(18,2);
    DECLARE @dur         INT;

    BEGIN TRY
        PRINT '================================================';
        PRINT 'Cargando la capa Oro (silver -> gold)';
        PRINT '================================================';

        -- --------------------------------------------------------------------
        -- 1. gold.dim_date (Calendario generado 2021-2025 + Feriados US-NY + -1)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();

        IF NOT EXISTS (SELECT 1 FROM gold.dim_date WHERE date_key = -1)
        BEGIN
            INSERT INTO gold.dim_date (
                date_key, full_date, year_num, quarter_num, quarter_label,
                month_num, month_name_es, year_month, month_start_date,
                day_of_month, day_of_week, day_name_es, is_weekend,
                is_holiday, holiday_name, holiday_type
            )
            VALUES (
                -1, '1900-01-01', 1900, 1, '1900-Q1',
                1, 'Desconocido', '1900-01', '1900-01-01',
                1, 1, 'Desconocido', 0,
                0, 'Sin feriado', 'None'
            );
        END;

        ;WITH date_seq AS (
            SELECT CAST('2021-01-01' AS DATE) AS d
            UNION ALL
            SELECT DATEADD(DAY, 1, d)
            FROM date_seq
            WHERE d < '2025-12-31'
        ),
        date_enriched AS (
            SELECT
                (YEAR(ds.d) * 10000) + (MONTH(ds.d) * 100) + DAY(ds.d) AS date_key,
                ds.d AS full_date,
                CAST(YEAR(ds.d) AS SMALLINT) AS year_num,
                CAST(DATEPART(QUARTER, ds.d) AS TINYINT) AS quarter_num,
                CONCAT(YEAR(ds.d), '-Q', DATEPART(QUARTER, ds.d)) AS quarter_label,
                CAST(MONTH(ds.d) AS TINYINT) AS month_num,
                CASE MONTH(ds.d)
                    WHEN 1  THEN N'Enero'      WHEN 2  THEN N'Febrero'
                    WHEN 3  THEN N'Marzo'      WHEN 4  THEN N'Abril'
                    WHEN 5  THEN N'Mayo'       WHEN 6  THEN N'Junio'
                    WHEN 7  THEN N'Julio'      WHEN 8  THEN N'Agosto'
                    WHEN 9  THEN N'Septiembre' WHEN 10 THEN N'Octubre'
                    WHEN 11 THEN N'Noviembre'  WHEN 12 THEN N'Diciembre'
                END AS month_name_es,
                CONVERT(CHAR(7), ds.d, 120) AS year_month,
                DATEFROMPARTS(YEAR(ds.d), MONTH(ds.d), 1) AS month_start_date,
                CAST(DAY(ds.d) AS TINYINT) AS day_of_month,
                -- 1900-01-01 fue Lunes => DATEDIFF % 7 + 1 garantiza 1=Lunes..7=Domingo sin depender de @@DATEFIRST
                CAST((DATEDIFF(DAY, '1900-01-01', ds.d) % 7) + 1 AS TINYINT) AS day_of_week,
                CASE (DATEDIFF(DAY, '1900-01-01', ds.d) % 7) + 1
                    WHEN 1 THEN N'Lunes'     WHEN 2 THEN N'Martes'
                    WHEN 3 THEN N'Miércoles' WHEN 4 THEN N'Jueves'
                    WHEN 5 THEN N'Viernes'   WHEN 6 THEN N'Sábado'
                    WHEN 7 THEN N'Domingo'
                END AS day_name_es,
                CASE WHEN (DATEDIFF(DAY, '1900-01-01', ds.d) % 7) + 1 IN (6, 7) THEN 1 ELSE 0 END AS is_weekend,
                CASE WHEN h.holiday_date IS NOT NULL THEN 1 ELSE 0 END AS is_holiday,
                ISNULL(h.holiday_name, 'Sin feriado') AS holiday_name,
                ISNULL(h.holiday_type, 'None') AS holiday_type
            FROM date_seq ds
            LEFT JOIN silver.nager_us_holidays h
                ON ds.d = h.holiday_date
        )
        MERGE gold.dim_date AS tgt
        USING date_enriched AS src
           ON tgt.date_key = src.date_key
        WHEN MATCHED AND (
                tgt.is_holiday   <> src.is_holiday
             OR tgt.holiday_name <> src.holiday_name
             OR tgt.holiday_type <> src.holiday_type
        ) THEN
            UPDATE SET
                tgt.is_holiday      = src.is_holiday,
                tgt.holiday_name    = src.holiday_name,
                tgt.holiday_type    = src.holiday_type,
                tgt.dwh_update_date = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (
                date_key, full_date, year_num, quarter_num, quarter_label,
                month_num, month_name_es, year_month, month_start_date,
                day_of_month, day_of_week, day_name_es, is_weekend,
                is_holiday, holiday_name, holiday_type
            )
            VALUES (
                src.date_key, src.full_date, src.year_num, src.quarter_num, src.quarter_label,
                src.month_num, src.month_name_es, src.year_month, src.month_start_date,
                src.day_of_month, src.day_of_week, src.day_name_es, src.is_weekend,
                src.is_holiday, src.holiday_name, src.holiday_type
            )
        OPTION (MAXRECURSION 2000);

        SELECT @rows_loaded = COUNT(*) FROM gold.dim_date;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'gold', 'gold.load_gold', 'gold.dim_date', 1826, 0, @rows_loaded, @dur, 'SUCCESS');

        -- --------------------------------------------------------------------
        -- 2. gold.dim_zone (SCD Tipo 1 · tlc_taxi_zones + dcp_nyc_population)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();
        SELECT @rows_read = COUNT(*) FROM silver.tlc_taxi_zones;

        IF NOT EXISTS (SELECT 1 FROM gold.dim_zone WHERE zone_key = -1)
        BEGIN
            SET IDENTITY_INSERT gold.dim_zone ON;
            INSERT INTO gold.dim_zone (
                zone_key, location_id, borough, zone_name, service_zone, is_known_zone,
                borough_pop_2010, borough_pop_2020, borough_pop_2030_proj,
                borough_share_2020_pct, borough_growth_10_20_pct
            )
            VALUES (
                -1, -1, 'Unknown', 'Unknown / Outside NYC', 'Unknown', 0,
                0, 0, 0, 0.00, 0.00
            );
            SET IDENTITY_INSERT gold.dim_zone OFF;
        END;

        ;WITH zone_src AS (
            SELECT
                z.location_id,
                z.borough,
                z.zone_name,
                z.service_zone,
                z.is_known_zone,
                ISNULL(p.pop_2010, 0)         AS borough_pop_2010,
                ISNULL(p.pop_2020, 0)         AS borough_pop_2020,
                ISNULL(p.pop_2030_proj, 0)    AS borough_pop_2030_proj,
                ISNULL(p.share_2020_pct, 0)   AS borough_share_2020_pct,
                ISNULL(p.growth_10_20_pct, 0) AS borough_growth_10_20_pct
            FROM silver.tlc_taxi_zones z
            LEFT JOIN silver.dcp_nyc_population p
                ON UPPER(REPLACE(TRIM(z.borough), 'The ', '')) = UPPER(REPLACE(TRIM(p.borough), 'The ', ''))
        )
        MERGE gold.dim_zone AS tgt
        USING zone_src AS src
           ON tgt.location_id = src.location_id
        WHEN MATCHED AND (
                tgt.borough                 <> src.borough
             OR tgt.zone_name               <> src.zone_name
             OR tgt.service_zone            <> src.service_zone
             OR tgt.is_known_zone           <> src.is_known_zone
             OR tgt.borough_pop_2020        <> src.borough_pop_2020
             OR tgt.borough_pop_2030_proj   <> src.borough_pop_2030_proj
        ) THEN
            UPDATE SET
                tgt.borough                  = src.borough,
                tgt.zone_name                = src.zone_name,
                tgt.service_zone             = src.service_zone,
                tgt.is_known_zone            = src.is_known_zone,
                tgt.borough_pop_2010         = src.borough_pop_2010,
                tgt.borough_pop_2020         = src.borough_pop_2020,
                tgt.borough_pop_2030_proj    = src.borough_pop_2030_proj,
                tgt.borough_share_2020_pct   = src.borough_share_2020_pct,
                tgt.borough_growth_10_20_pct = src.borough_growth_10_20_pct,
                tgt.dwh_update_date          = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (
                location_id, borough, zone_name, service_zone, is_known_zone,
                borough_pop_2010, borough_pop_2020, borough_pop_2030_proj,
                borough_share_2020_pct, borough_growth_10_20_pct
            )
            VALUES (
                src.location_id, src.borough, src.zone_name, src.service_zone, src.is_known_zone,
                src.borough_pop_2010, src.borough_pop_2020, src.borough_pop_2030_proj,
                src.borough_share_2020_pct, src.borough_growth_10_20_pct
            );

        SELECT @rows_loaded = COUNT(*) FROM gold.dim_zone;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'gold', 'gold.load_gold', 'gold.dim_zone', @rows_read, 0, @rows_loaded, @dur, 'SUCCESS');

        -- --------------------------------------------------------------------
        -- 3. gold.dim_weather (SCD Tipo 1 · openmeteo_nyc_weather + -1)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();
        SELECT @rows_read = COUNT(*) FROM silver.openmeteo_nyc_weather;

        IF NOT EXISTS (SELECT 1 FROM gold.dim_weather WHERE weather_key = -1)
        BEGIN
            SET IDENTITY_INSERT gold.dim_weather ON;
            INSERT INTO gold.dim_weather (
                weather_key, weather_date, temp_max_c, temp_min_c, temp_avg_c,
                precipitation_mm, rain_mm, snowfall_cm, wind_max_kmh,
                weather_condition, is_adverse_weather
            )
            VALUES (-1, '1900-01-01', 0, 0, 0, 0, 0, 0, 0, 'Sin datos', 0);
            SET IDENTITY_INSERT gold.dim_weather OFF;
        END;

        MERGE gold.dim_weather AS tgt
        USING silver.openmeteo_nyc_weather AS src
           ON tgt.weather_date = src.weather_date
        WHEN MATCHED AND (
                tgt.temp_max_c        <> src.temp_max_c
             OR tgt.temp_min_c        <> src.temp_min_c
             OR tgt.precipitation_mm  <> src.precipitation_mm
             OR tgt.snowfall_cm       <> src.snowfall_cm
             OR tgt.weather_condition <> src.weather_condition
        ) THEN
            UPDATE SET
                tgt.temp_max_c         = src.temp_max_c,
                tgt.temp_min_c         = src.temp_min_c,
                tgt.temp_avg_c         = src.temp_avg_c,
                tgt.precipitation_mm   = src.precipitation_mm,
                tgt.rain_mm            = src.rain_mm,
                tgt.snowfall_cm        = src.snowfall_cm,
                tgt.wind_max_kmh       = src.wind_max_kmh,
                tgt.weather_condition  = src.weather_condition,
                tgt.is_adverse_weather = src.is_adverse_weather,
                tgt.dwh_update_date    = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (
                weather_date, temp_max_c, temp_min_c, temp_avg_c,
                precipitation_mm, rain_mm, snowfall_cm, wind_max_kmh,
                weather_condition, is_adverse_weather
            )
            VALUES (
                src.weather_date, src.temp_max_c, src.temp_min_c, src.temp_avg_c,
                src.precipitation_mm, src.rain_mm, src.snowfall_cm, src.wind_max_kmh,
                src.weather_condition, src.is_adverse_weather
            );

        SELECT @rows_loaded = COUNT(*) FROM gold.dim_weather;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'gold', 'gold.load_gold', 'gold.dim_weather', @rows_read, 0, @rows_loaded, @dur, 'SUCCESS');

        -- --------------------------------------------------------------------
        -- 4. gold.dim_vendor (SCD Tipo 2 · Versionado histórico de proveedores)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();

        IF NOT EXISTS (SELECT 1 FROM gold.dim_vendor WHERE vendor_key = -1)
        BEGIN
            SET IDENTITY_INSERT gold.dim_vendor ON;
            INSERT INTO gold.dim_vendor (
                vendor_key, vendor_id, vendor_name, vendor_brand,
                effective_from, effective_to, is_current
            )
            VALUES (-1, -1, 'Desconocido', 'Unknown', '1900-01-01', '9999-12-31', 1);
            SET IDENTITY_INSERT gold.dim_vendor OFF;
        END;

        ;WITH vendor_versions AS (
            SELECT 1 AS vendor_id, N'Creative Mobile Technologies, LLC' AS vendor_name, N'CMT'                   AS vendor_brand, CAST('2021-01-01' AS DATE) AS effective_from, CAST('9999-12-31' AS DATE) AS effective_to, CAST(1 AS BIT) AS is_current
            UNION ALL
            SELECT 2,              N'VeriFone Inc.',                     N'VeriFone (2021-2023)',   CAST('2021-01-01' AS DATE),                   CAST('2023-12-31' AS DATE),                 CAST(0 AS BIT)
            UNION ALL
            SELECT 2,              N'Curb Mobility, LLC',                N'Curb Mobility (2024+)',  CAST('2024-01-01' AS DATE),                   CAST('9999-12-31' AS DATE),                 CAST(1 AS BIT)
            UNION ALL
            SELECT 5,              N'Operador Heredado 5 (Legacy)',      N'Legacy V5',              CAST('2021-01-01' AS DATE),                   CAST('9999-12-31' AS DATE),                 CAST(1 AS BIT)
            UNION ALL
            SELECT 6,              N'Myle Technologies Inc',             N'Myle Tech (2025+)',      CAST('2021-01-01' AS DATE),                   CAST('9999-12-31' AS DATE),                 CAST(1 AS BIT)
        )
        MERGE gold.dim_vendor AS tgt
        USING vendor_versions AS src
           ON tgt.vendor_id      = src.vendor_id
          AND tgt.effective_from = src.effective_from
        WHEN MATCHED AND (
                tgt.vendor_name  <> src.vendor_name
             OR tgt.vendor_brand <> src.vendor_brand
             OR tgt.effective_to <> src.effective_to
             OR tgt.is_current   <> src.is_current
        ) THEN
            UPDATE SET
                tgt.vendor_name     = src.vendor_name,
                tgt.vendor_brand    = src.vendor_brand,
                tgt.effective_to    = src.effective_to,
                tgt.is_current      = src.is_current,
                tgt.dwh_update_date = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (vendor_id, vendor_name, vendor_brand, effective_from, effective_to, is_current)
            VALUES (src.vendor_id, src.vendor_name, src.vendor_brand, src.effective_from, src.effective_to, src.is_current);

        SELECT @rows_loaded = COUNT(*) FROM gold.dim_vendor;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'gold', 'gold.load_gold', 'gold.dim_vendor', 5, 0, @rows_loaded, @dur, 'SUCCESS');

        -- --------------------------------------------------------------------
        -- 5. gold.dim_payment_type (SCD Tipo 1)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();

        IF NOT EXISTS (SELECT 1 FROM gold.dim_payment_type WHERE payment_key = -1)
        BEGIN
            SET IDENTITY_INSERT gold.dim_payment_type ON;
            INSERT INTO gold.dim_payment_type (payment_key, payment_type_id, payment_type_name, payment_type_es, is_digital_payment, is_tip_eligible)
            VALUES (-1, -1, 'Unknown', N'Desconocido', 0, 0);
            SET IDENTITY_INSERT gold.dim_payment_type OFF;
        END;

        ;WITH pay_src AS (
            SELECT 0 AS payment_type_id, N'Flex Fare trip' AS payment_type_name, N'Flex Fare / Sin desglose' AS payment_type_es, CAST(0 AS BIT) AS is_digital_payment, CAST(0 AS BIT) AS is_tip_eligible
            UNION ALL SELECT 1, N'Credit card', N'Tarjeta de crédito', 1, 1
            UNION ALL SELECT 2, N'Cash',        N'Efectivo',           0, 0
            UNION ALL SELECT 3, N'No charge',   N'Sin cargo',          0, 0
            UNION ALL SELECT 4, N'Dispute',     N'Disputa',            0, 0
            UNION ALL SELECT 5, N'Unknown',     N'Desconocido',        0, 0
            UNION ALL SELECT 6, N'Voided trip', N'Viaje anulado',      0, 0
        )
        MERGE gold.dim_payment_type AS tgt
        USING pay_src AS src
           ON tgt.payment_type_id = src.payment_type_id
        WHEN MATCHED AND (
                tgt.payment_type_name  <> src.payment_type_name
             OR tgt.payment_type_es    <> src.payment_type_es
             OR tgt.is_digital_payment <> src.is_digital_payment
        ) THEN
            UPDATE SET
                tgt.payment_type_name  = src.payment_type_name,
                tgt.payment_type_es    = src.payment_type_es,
                tgt.is_digital_payment = src.is_digital_payment,
                tgt.is_tip_eligible    = src.is_tip_eligible,
                tgt.dwh_update_date    = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (payment_type_id, payment_type_name, payment_type_es, is_digital_payment, is_tip_eligible)
            VALUES (src.payment_type_id, src.payment_type_name, src.payment_type_es, src.is_digital_payment, src.is_tip_eligible);

        SELECT @rows_loaded = COUNT(*) FROM gold.dim_payment_type;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'gold', 'gold.load_gold', 'gold.dim_payment_type', 7, 0, @rows_loaded, @dur, 'SUCCESS');

        -- --------------------------------------------------------------------
        -- 6. gold.dim_rate_code (SCD Tipo 1)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();

        IF NOT EXISTS (SELECT 1 FROM gold.dim_rate_code WHERE rate_code_key = -1)
        BEGIN
            SET IDENTITY_INSERT gold.dim_rate_code ON;
            INSERT INTO gold.dim_rate_code (rate_code_key, rate_code_id, rate_code_name, rate_category)
            VALUES (-1, -1, 'Unknown', 'Unknown');
            SET IDENTITY_INSERT gold.dim_rate_code OFF;
        END;

        ;WITH rate_src AS (
            SELECT 1  AS rate_code_id, N'Standard rate'         AS rate_code_name, N'Estándar Urbana'     AS rate_category
            UNION ALL SELECT 2,  N'JFK',                   N'Aeropuerto'
            UNION ALL SELECT 3,  N'Newark',                N'Aeropuerto'
            UNION ALL SELECT 4,  N'Nassau or Westchester', N'Suburbana'
            UNION ALL SELECT 5,  N'Negotiated fare',       N'Tarifa Negociada'
            UNION ALL SELECT 6,  N'Group ride',            N'Viaje Compartido'
            UNION ALL SELECT 99, N'Null / Flex Dispatch',  N'Flex / Sin código'
        )
        MERGE gold.dim_rate_code AS tgt
        USING rate_src AS src
           ON tgt.rate_code_id = src.rate_code_id
        WHEN MATCHED AND (tgt.rate_code_name <> src.rate_code_name OR tgt.rate_category <> src.rate_category) THEN
            UPDATE SET
                tgt.rate_code_name  = src.rate_code_name,
                tgt.rate_category   = src.rate_category,
                tgt.dwh_update_date = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (rate_code_id, rate_code_name, rate_category)
            VALUES (src.rate_code_id, src.rate_code_name, src.rate_category);

        SELECT @rows_loaded = COUNT(*) FROM gold.dim_rate_code;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'gold', 'gold.load_gold', 'gold.dim_rate_code', 7, 0, @rows_loaded, @dur, 'SUCCESS');

        -- --------------------------------------------------------------------
        -- 7. gold.fact_trips (Hechos atómicos · Idempotente via TRUNCATE + INSERT)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();
        SELECT @rows_read = COUNT(*),
               @src_sum   = ISNULL(SUM(total_amount), 0.00)
        FROM silver.tlc_green_trips;

        -- Las claves de viaje se regeneran. Los modelos se vuelven a ejecutar tras la carga.
        TRUNCATE TABLE gold.ml_trip_tip_predictions;
        TRUNCATE TABLE gold.ml_zone_segments;
        DELETE FROM gold.ml_forecast_monthly;
        DELETE FROM gold.ml_forecast_metrics;
        TRUNCATE TABLE gold.fact_trips;

        -- Deshabilitar índices no agrupados durante carga masiva para minimizar log y splits
        ALTER INDEX ix_fact_trips_date_key     ON gold.fact_trips DISABLE;
        ALTER INDEX ix_fact_trips_pu_zone      ON gold.fact_trips DISABLE;
        ALTER INDEX ix_fact_trips_payment_date ON gold.fact_trips DISABLE;

        INSERT INTO gold.fact_trips WITH (TABLOCK) (
            trip_silver_id, date_key, pu_zone_key, do_zone_key,
            weather_key, vendor_key, payment_key, rate_code_key,
            pickup_datetime, pickup_hour, trip_type_id, is_flex_dispatch,
            store_and_fwd_flag, is_passenger_imputed, is_zero_distance, is_high_tip,
            trip_count, passenger_count, trip_duration_min, trip_distance_mi,
            fare_amount, extra_amount, mta_tax, tip_amount, tolls_amount,
            improvement_surcharge, congestion_surcharge, cbd_congestion_fee,
            total_amount, tip_pct
        )
        SELECT
            t.trip_silver_id,
            ISNULL(d.date_key, -1)       AS date_key,
            ISNULL(pu.zone_key, -1)      AS pu_zone_key,
            ISNULL(doz.zone_key, -1)     AS do_zone_key,
            ISNULL(w.weather_key, -1)    AS weather_key,
            ISNULL(v.vendor_key, -1)     AS vendor_key,
            ISNULL(p.payment_key, -1)    AS payment_key,
            ISNULL(r.rate_code_key, -1)  AS rate_code_key,
            t.pickup_datetime,
            t.pickup_hour,
            CAST(t.trip_type_id AS TINYINT),
            t.is_flex_dispatch,
            t.store_and_fwd_flag,
            t.is_passenger_imputed,
            t.is_zero_distance,
            t.is_high_tip,
            1 AS trip_count,
            CAST(t.passenger_count AS TINYINT),
            t.trip_duration_min,
            t.trip_distance_mi,
            t.fare_amount,
            t.extra,
            t.mta_tax,
            t.tip_amount,
            t.tolls_amount,
            t.improvement_surcharge,
            t.congestion_surcharge,
            t.cbd_congestion_fee,
            t.total_amount,
            t.tip_pct
        FROM silver.tlc_green_trips t
        LEFT JOIN gold.dim_date d
            ON t.pickup_date = d.full_date
        LEFT JOIN gold.dim_zone pu
            ON t.pu_location_id = pu.location_id
        LEFT JOIN gold.dim_zone doz
            ON t.do_location_id = doz.location_id
        LEFT JOIN gold.dim_weather w
            ON t.pickup_date = w.weather_date
        LEFT JOIN gold.dim_vendor v
            ON t.vendor_id = v.vendor_id
           AND t.pickup_date BETWEEN v.effective_from AND v.effective_to
        LEFT JOIN gold.dim_payment_type p
            ON t.payment_type_id = p.payment_type_id
        LEFT JOIN gold.dim_rate_code r
            ON t.rate_code_id = r.rate_code_id;

        ALTER INDEX ix_fact_trips_date_key     ON gold.fact_trips REBUILD;
        ALTER INDEX ix_fact_trips_pu_zone      ON gold.fact_trips REBUILD;
        ALTER INDEX ix_fact_trips_payment_date ON gold.fact_trips REBUILD;

        SELECT @rows_loaded = COUNT(*),
               @tgt_sum     = ISNULL(SUM(total_amount), 0.00)
        FROM gold.fact_trips;

        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (
            batch_run_id, layer_name, procedure_name, table_name,
            rows_read, rows_rejected, rows_loaded,
            source_amount_sum, target_amount_sum, duration_sec, status
        )
        VALUES (
            @batch_run_id, 'gold', 'gold.load_gold', 'gold.fact_trips',
            @rows_read, 0, @rows_loaded,
            @src_sum, @tgt_sum, @dur, 'SUCCESS'
        );

        -- --------------------------------------------------------------------
        -- 8. gold.agg_monthly_trips (Serie temporal mensual conformada)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();
        TRUNCATE TABLE gold.agg_monthly_trips;

        ;WITH cal_month AS (
            SELECT
                d.year_month,
                d.month_start_date,
                d.year_num,
                d.month_num,
                SUM(CAST(d.is_holiday AS INT)) AS holiday_days,
                SUM(CAST(ISNULL(w.is_adverse_weather, 0) AS INT)) AS adverse_weather_days,
                CAST(AVG(w.temp_avg_c) AS DECIMAL(5,2)) AS avg_temp_c,
                CAST(SUM(w.precipitation_mm) AS DECIMAL(8,2)) AS total_precip_mm
            FROM gold.dim_date d
            LEFT JOIN gold.dim_weather w
                ON d.full_date = w.weather_date
            WHERE d.date_key > 0
            GROUP BY d.year_month, d.month_start_date, d.year_num, d.month_num
        ),
        trip_month AS (
            SELECT
                d.year_month,
                COUNT_BIG(*) AS total_trips,
                SUM(CAST(f.passenger_count AS INT)) AS total_passengers,
                CAST(SUM(f.total_amount) AS DECIMAL(18,2)) AS total_revenue_usd,
                CAST(SUM(f.fare_amount)  AS DECIMAL(18,2)) AS total_fare_usd,
                CAST(SUM(f.tip_amount)   AS DECIMAL(18,2)) AS total_tip_usd,
                CAST(AVG(f.total_amount) AS DECIMAL(10,2)) AS avg_ticket_usd,
                CAST(AVG(f.trip_distance_mi) AS DECIMAL(10,2)) AS avg_distance_mi,
                CAST(AVG(f.trip_duration_min) AS DECIMAL(10,2)) AS avg_duration_min,
                SUM(CASE WHEN p.payment_type_id = 1 THEN 1 ELSE 0 END) AS card_trips,
                SUM(CASE WHEN p.payment_type_id = 1 AND f.is_high_tip = 1 THEN 1 ELSE 0 END) AS high_tip_card_trips
            FROM gold.fact_trips f
            INNER JOIN gold.dim_date         d ON f.date_key    = d.date_key
            INNER JOIN gold.dim_payment_type p ON f.payment_key = p.payment_key
            WHERE d.date_key > 0
            GROUP BY d.year_month
        )
        INSERT INTO gold.agg_monthly_trips (
            year_month, month_start_date, year_num, month_num,
            total_trips, total_passengers, total_revenue_usd, total_fare_usd, total_tip_usd,
            avg_ticket_usd, avg_distance_mi, avg_duration_min,
            card_trips, high_tip_card_trips, high_tip_rate_pct,
            adverse_weather_days, holiday_days, avg_temp_c, total_precip_mm
        )
        SELECT
            c.year_month,
            c.month_start_date,
            c.year_num,
            c.month_num,
            t.total_trips,
            t.total_passengers,
            t.total_revenue_usd,
            t.total_fare_usd,
            t.total_tip_usd,
            t.avg_ticket_usd,
            t.avg_distance_mi,
            t.avg_duration_min,
            t.card_trips,
            t.high_tip_card_trips,
            CAST(ISNULL(100.0 * t.high_tip_card_trips / NULLIF(t.card_trips, 0), 0.00) AS DECIMAL(6,2)),
            CAST(c.adverse_weather_days AS TINYINT),
            CAST(c.holiday_days AS TINYINT),
            c.avg_temp_c,
            c.total_precip_mm
        FROM cal_month c
        INNER JOIN trip_month t
            ON c.year_month = t.year_month
        ORDER BY c.month_start_date;

        SELECT @rows_loaded = COUNT(*),
               @tgt_sum     = ISNULL(SUM(total_revenue_usd), 0.00)
        FROM gold.agg_monthly_trips;

        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (
            batch_run_id, layer_name, procedure_name, table_name,
            rows_read, rows_rejected, rows_loaded,
            source_amount_sum, target_amount_sum, duration_sec, status
        )
        VALUES (
            @batch_run_id, 'gold', 'gold.load_gold', 'gold.agg_monthly_trips',
            @rows_read, 0, @rows_loaded,
            @src_sum, @tgt_sum, @dur, 'SUCCESS'
        );

        PRINT '>> gold.fact_trips cargada: ' + CAST(@rows_read AS NVARCHAR) + ' filas | Total USD: ' + CAST(@src_sum AS NVARCHAR);
        PRINT '>> gold.agg_monthly_trips cargada: ' + CAST(@rows_loaded AS NVARCHAR) + ' meses.';
        PRINT '================================================';
        PRINT 'Carga de la capa Oro completada en ' + CAST(DATEDIFF(SECOND, @batch_start, SYSDATETIME()) AS NVARCHAR) + ' s';
        PRINT '================================================';
    END TRY
    BEGIN CATCH
        DECLARE @errmsg NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status, error_message)
        VALUES (@batch_run_id, 'gold', 'gold.load_gold', 'ERROR_GOLD', 0, 0, 0, DATEDIFF(SECOND, @batch_start, SYSDATETIME()), 'FAILED', @errmsg);
        PRINT 'ERROR EN CAPA ORO: ' + @errmsg;
        THROW;
    END CATCH
END;
GO
