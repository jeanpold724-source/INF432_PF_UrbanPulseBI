/*
===============================================================================
Procedimiento almacenado: Cargar la capa Plata (02_proc_load_silver.sql)
===============================================================================
Propósito del script:
    Lleva los datos de 'bronze' a 'silver' aplicando reglas de limpieza,
    tipado, estandarización, deduplicación y envío de filas inválidas a la
    cuarentena (etl.dwh_rejected_rows), registrando cifras de control que
    cuadran exactamente entre Bronce, Plata y Rechazos.

Ejemplo de uso:
    EXEC silver.load_silver;
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

CREATE OR ALTER PROCEDURE silver.load_silver
    @batch_run_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @batch_run_id IS NULL SET @batch_run_id = NEWID();

    DECLARE @batch_start DATETIME2 = SYSDATETIME();
    DECLARE @t_start     DATETIME2;
    DECLARE @rows_read   BIGINT;
    DECLARE @rows_loaded BIGINT;
    DECLARE @rows_rej    BIGINT;
    DECLARE @src_sum     DECIMAL(18,2);
    DECLARE @tgt_sum     DECIMAL(18,2);
    DECLARE @rej_sum     DECIMAL(18,2);
    DECLARE @dur         INT;

    BEGIN TRY
        PRINT '================================================';
        PRINT 'Cargando la capa Plata (bronze -> silver)';
        PRINT '================================================';

        -- Limpiar cuarentena de la última ejecución para evitar duplicados de auditoría;
        -- el historial acumulado por lote permanece en dwh_load_log y dwh_reject_summary_log.
        TRUNCATE TABLE etl.dwh_rejected_rows;

        -- --------------------------------------------------------------------
        -- 1. silver.tlc_taxi_zones
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();
        SELECT @rows_read = COUNT(*) FROM bronze.tlc_taxi_zones;

        -- Enviar a cuarentena si hubiera LocationID nulo o duplicado
        ;WITH z_ranked AS (
            SELECT *,
                   ROW_NUMBER() OVER (PARTITION BY LocationID ORDER BY LocationID) AS rn
            FROM bronze.tlc_taxi_zones
        )
        INSERT INTO etl.dwh_rejected_rows (batch_run_id, source_table, rule_code, rule_description, raw_payload, rejected_amount)
        SELECT @batch_run_id, 'bronze.tlc_taxi_zones',
               CASE WHEN LocationID IS NULL THEN 'DQ_ZON_NULL_ID' ELSE 'DQ_ZON_DUPLICATE' END,
               CASE WHEN LocationID IS NULL THEN 'LocationID nulo en catálogo de zonas' ELSE 'LocationID duplicado en catálogo de zonas' END,
               CONCAT('LocationID=', ISNULL(CAST(LocationID AS NVARCHAR(20)),'NULL'), '|Borough=', ISNULL(Borough,'NULL')),
               0.00
        FROM z_ranked
        WHERE LocationID IS NULL OR rn > 1;

        TRUNCATE TABLE silver.tlc_taxi_zones;
        ;WITH z_ranked AS (
            SELECT *,
                   ROW_NUMBER() OVER (PARTITION BY LocationID ORDER BY LocationID) AS rn
            FROM bronze.tlc_taxi_zones
            WHERE LocationID IS NOT NULL
        )
        INSERT INTO silver.tlc_taxi_zones (location_id, borough, zone_name, service_zone, is_known_zone)
        SELECT
            LocationID,
            CASE
                WHEN LocationID = 264 OR UPPER(TRIM(ISNULL(Borough, ''))) IN ('', 'UNKNOWN') THEN 'Unknown'
                WHEN LocationID = 265 AND TRIM(ISNULL(Borough, '')) = '' THEN 'Outside NYC'
                ELSE TRIM(Borough)
            END AS borough,
            CASE
                WHEN LocationID = 264 OR TRIM(ISNULL(Zone, '')) = '' THEN 'Unknown Zone'
                ELSE TRIM(Zone)
            END AS zone_name,
            CASE
                WHEN LocationID IN (264, 265) OR TRIM(ISNULL(service_zone, '')) = '' THEN 'Unknown'
                ELSE TRIM(service_zone)
            END AS service_zone,
            CASE WHEN LocationID IN (264, 265) THEN 0 ELSE 1 END AS is_known_zone
        FROM z_ranked
        WHERE rn = 1;

        SELECT @rows_loaded = COUNT(*) FROM silver.tlc_taxi_zones;
        SELECT @rows_rej = COUNT(*) FROM etl.dwh_rejected_rows WHERE source_table = 'bronze.tlc_taxi_zones';
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'silver', 'silver.load_silver', 'silver.tlc_taxi_zones', @rows_read, @rows_rej, @rows_loaded, @dur, 'SUCCESS');
        PRINT '>> silver.tlc_taxi_zones: leídas ' + CAST(@rows_read AS NVARCHAR) + ', cargadas ' + CAST(@rows_loaded AS NVARCHAR) + ', rechazadas ' + CAST(@rows_rej AS NVARCHAR);

        -- --------------------------------------------------------------------
        -- 2. silver.dcp_nyc_population (solo los 5 boroughs; 'NYC Total' se excluye con registro)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();
        SELECT @rows_read = COUNT(*) FROM bronze.dcp_nyc_population;

        TRUNCATE TABLE silver.dcp_nyc_population;
        INSERT INTO silver.dcp_nyc_population (borough, pop_2010, pop_2020, pop_2030_proj, share_2020_pct, growth_10_20_pct)
        SELECT
            TRIM(borough) AS borough,
            _2010,
            _2020,
            _2030,
            _2020_boro_share_of_nyc_total,
            CAST(ROUND(((_2020 - _2010) * 100.0) / NULLIF(_2010, 0), 2) AS DECIMAL(6,2)) AS growth_10_20_pct
        FROM bronze.dcp_nyc_population
        WHERE TRIM(ISNULL(borough, '')) <> ''
          AND UPPER(TRIM(borough)) <> 'NYC TOTAL';

        -- Registrar fila agregada NYC Total como excluida intencionalmente para no duplicar población
        INSERT INTO etl.dwh_rejected_rows (batch_run_id, source_table, rule_code, rule_description, raw_payload, rejected_amount)
        SELECT @batch_run_id, 'bronze.dcp_nyc_population', 'DQ_POP_TOTAL_ROW',
               'Fila agregada NYC Total excluida para mantener grano de Borough en dimensión',
               CONCAT('borough=', TRIM(borough), '|pop2020=', _2020),
               0.00
        FROM bronze.dcp_nyc_population
        WHERE UPPER(TRIM(borough)) = 'NYC TOTAL';

        SELECT @rows_loaded = COUNT(*) FROM silver.dcp_nyc_population;
        SELECT @rows_rej = COUNT(*) FROM etl.dwh_rejected_rows WHERE source_table = 'bronze.dcp_nyc_population';
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'silver', 'silver.load_silver', 'silver.dcp_nyc_population', @rows_read, @rows_rej, @rows_loaded, @dur, 'SUCCESS');
        PRINT '>> silver.dcp_nyc_population: leídas ' + CAST(@rows_read AS NVARCHAR) + ', cargadas ' + CAST(@rows_loaded AS NVARCHAR) + ', excluidas ' + CAST(@rows_rej AS NVARCHAR);

        -- --------------------------------------------------------------------
        -- 3. silver.openmeteo_nyc_weather
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();
        SELECT @rows_read = COUNT(*) FROM bronze.openmeteo_nyc_weather;

        TRUNCATE TABLE silver.openmeteo_nyc_weather;
        INSERT INTO silver.openmeteo_nyc_weather (
            weather_date, temp_max_c, temp_min_c, temp_avg_c,
            precipitation_mm, rain_mm, snowfall_cm, wind_max_kmh,
            weather_condition, is_adverse_weather
        )
        SELECT
            [time] AS weather_date,
            temperature_2m_max,
            temperature_2m_min,
            CAST(ROUND((temperature_2m_max + temperature_2m_min) / 2.0, 2) AS DECIMAL(5,2)) AS temp_avg_c,
            ISNULL(precipitation_sum, 0.00),
            ISNULL(rain_sum, 0.00),
            ISNULL(snowfall_sum, 0.00),
            ISNULL(wind_speed_10m_max, 0.00),
            CASE
                WHEN ISNULL(snowfall_sum, 0) >= 0.50 THEN 'Nieve'
                WHEN ISNULL(rain_sum, 0) >= 10.00    THEN 'Lluvia fuerte'
                WHEN ISNULL(precipitation_sum, 0) >= 1.00 THEN 'Lluvia ligera'
                ELSE 'Despejado / Seco'
            END AS weather_condition,
            CASE
                WHEN ISNULL(precipitation_sum, 0) >= 5.00 OR ISNULL(snowfall_sum, 0) >= 0.50 THEN 1
                ELSE 0
            END AS is_adverse_weather
        FROM bronze.openmeteo_nyc_weather
        WHERE [time] BETWEEN '2021-01-01' AND '2025-12-31';

        SELECT @rows_loaded = COUNT(*) FROM silver.openmeteo_nyc_weather;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'silver', 'silver.load_silver', 'silver.openmeteo_nyc_weather', @rows_read, 0, @rows_loaded, @dur, 'SUCCESS');
        PRINT '>> silver.openmeteo_nyc_weather: leídas ' + CAST(@rows_read AS NVARCHAR) + ', cargadas ' + CAST(@rows_loaded AS NVARCHAR);

        -- --------------------------------------------------------------------
        -- 4. silver.nager_us_holidays (filtrar aplicables a US-NY y deduplicar por fecha)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();
        SELECT @rows_read = COUNT(*) FROM bronze.nager_us_holidays;

        INSERT INTO etl.dwh_rejected_rows (batch_run_id, source_table, rule_code, rule_description, raw_payload, rejected_amount)
        SELECT @batch_run_id, 'bronze.nager_us_holidays', 'DQ_HOL_NON_NY_STATE',
               'Feriado estatal fuera de Nueva York (no aplica a US-NY)',
               CONCAT('date=', [date], '|name=', localName, '|counties=', ISNULL(counties,'')),
               0.00
        FROM bronze.nager_us_holidays
        WHERE UPPER(TRIM(ISNULL([global], ''))) <> 'TRUE'
          AND ISNULL(counties, '') NOT LIKE '%US-NY%';

        TRUNCATE TABLE silver.nager_us_holidays;
        ;WITH ny_hol AS (
            SELECT
                [date] AS holiday_date,
                TRIM(localName) AS holiday_name,
                CASE WHEN UPPER(TRIM(ISNULL([global], ''))) = 'TRUE' THEN 1 ELSE 0 END AS is_global_us,
                1 AS is_ny_applicable,
                ISNULL(NULLIF(TRIM([types]), ''), 'Public') AS holiday_type,
                ROW_NUMBER() OVER (
                    PARTITION BY [date]
                    ORDER BY CASE WHEN UPPER(TRIM(ISNULL([global], ''))) = 'TRUE' THEN 0 ELSE 1 END, localName
                ) AS rn
            FROM bronze.nager_us_holidays
            WHERE UPPER(TRIM(ISNULL([global], ''))) = 'TRUE'
               OR ISNULL(counties, '') LIKE '%US-NY%'
        )
        INSERT INTO silver.nager_us_holidays (holiday_date, holiday_name, is_global_us, is_ny_applicable, holiday_type)
        SELECT holiday_date, holiday_name, is_global_us, is_ny_applicable, holiday_type
        FROM ny_hol
        WHERE rn = 1;

        -- Registrar si existiera duplicado en la misma fecha dentro de US-NY
        ;WITH ny_hol_dup AS (
            SELECT [date], localName,
                   ROW_NUMBER() OVER (
                       PARTITION BY [date]
                       ORDER BY CASE WHEN UPPER(TRIM(ISNULL([global], ''))) = 'TRUE' THEN 0 ELSE 1 END, localName
                   ) AS rn
            FROM bronze.nager_us_holidays
            WHERE UPPER(TRIM(ISNULL([global], ''))) = 'TRUE'
               OR ISNULL(counties, '') LIKE '%US-NY%'
        )
        INSERT INTO etl.dwh_rejected_rows (batch_run_id, source_table, rule_code, rule_description, raw_payload, rejected_amount)
        SELECT @batch_run_id, 'bronze.nager_us_holidays', 'DQ_HOL_DUP_DATE',
               'Segundo feriado en la misma fecha para US-NY (se conserva el federal/principal)',
               CONCAT('date=', [date], '|name=', localName),
               0.00
        FROM ny_hol_dup
        WHERE rn > 1;

        SELECT @rows_loaded = COUNT(*) FROM silver.nager_us_holidays;
        SELECT @rows_rej = COUNT(*) FROM etl.dwh_rejected_rows WHERE source_table = 'bronze.nager_us_holidays';
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status)
        VALUES (@batch_run_id, 'silver', 'silver.load_silver', 'silver.nager_us_holidays', @rows_read, @rows_rej, @rows_loaded, @dur, 'SUCCESS');
        PRINT '>> silver.nager_us_holidays: leídas ' + CAST(@rows_read AS NVARCHAR) + ', cargadas ' + CAST(@rows_loaded AS NVARCHAR) + ', rechazadas/excluidas ' + CAST(@rows_rej AS NVARCHAR);

        -- --------------------------------------------------------------------
        -- 5. silver.tlc_green_trips (limpieza, tipado, deduplicación y cuarentena)
        -- --------------------------------------------------------------------
        SET @t_start = SYSDATETIME();
        SELECT @rows_read = COUNT(*),
               @src_sum   = ISNULL(SUM(total_amount), 0.00)
        FROM bronze.tlc_green_trips;

        IF OBJECT_ID('tempdb..#trips_eval') IS NOT NULL DROP TABLE #trips_eval;

        SELECT
            *,
            ROW_NUMBER() OVER (
                PARTITION BY VendorID, lpep_pickup_datetime, lpep_dropoff_datetime,
                             PULocationID, DOLocationID, fare_amount, total_amount
                ORDER BY trip_distance DESC, tip_amount DESC
            ) AS dup_rn,
            CASE
                WHEN lpep_pickup_datetime IS NULL
                  OR lpep_dropoff_datetime IS NULL
                  OR lpep_pickup_datetime < '2021-01-01'
                  OR lpep_pickup_datetime >= '2026-01-01' THEN 'DQ_TRP_DATE_RANGE'
                WHEN lpep_dropoff_datetime <= lpep_pickup_datetime THEN 'DQ_TRP_BAD_DURATION'
                WHEN DATEDIFF(SECOND, lpep_pickup_datetime, lpep_dropoff_datetime) > 43200 THEN 'DQ_TRP_EXTREME_DURATION'
                WHEN fare_amount IS NULL OR total_amount IS NULL
                  OR fare_amount <= 0 OR total_amount <= 0 THEN 'DQ_TRP_NONPOSITIVE_AMOUNT'
                WHEN trip_distance IS NULL OR trip_distance < 0 OR trip_distance > 200 THEN 'DQ_TRP_EXTREME_DISTANCE'
                ELSE NULL
            END AS dq_rule
        INTO #trips_eval
        FROM bronze.tlc_green_trips;

        -- Clasificar regla final (si pasó reglas de rango, revisar si es duplicado exacto)
        INSERT INTO etl.dwh_rejected_rows (
            batch_run_id, source_table, rule_code, rule_description, raw_payload, rejected_amount
        )
        SELECT
            @batch_run_id,
            'bronze.tlc_green_trips',
            ISNULL(dq_rule, 'DQ_TRP_DUPLICATE') AS rule_code,
            CASE ISNULL(dq_rule, 'DQ_TRP_DUPLICATE')
                WHEN 'DQ_TRP_DATE_RANGE'         THEN 'Fecha de recogida fuera del rango válido 2021-01-01..2025-12-31'
                WHEN 'DQ_TRP_BAD_DURATION'       THEN 'Hora de fin menor o igual a la hora de inicio'
                WHEN 'DQ_TRP_EXTREME_DURATION'   THEN 'Duración del viaje superior a 12 horas (43 200 s)'
                WHEN 'DQ_TRP_NONPOSITIVE_AMOUNT' THEN 'Tarifa base o importe total nulo, cero o negativo'
                WHEN 'DQ_TRP_EXTREME_DISTANCE'   THEN 'Distancia nula, negativa o superior a 200 millas'
                WHEN 'DQ_TRP_DUPLICATE'          THEN 'Registro duplicado según clave natural compuesta del viaje'
            END AS rule_description,
            CONCAT(
                'V=', ISNULL(CAST(VendorID AS NVARCHAR(10)),'NULL'),
                '|PU=', CONVERT(NVARCHAR(19), lpep_pickup_datetime, 120),
                '|PULoc=', ISNULL(CAST(PULocationID AS NVARCHAR(10)),'NULL'),
                '|DOLoc=', ISNULL(CAST(DOLocationID AS NVARCHAR(10)),'NULL'),
                '|Dist=', ISNULL(CAST(trip_distance AS NVARCHAR(20)),'NULL'),
                '|Fare=', ISNULL(CAST(fare_amount AS NVARCHAR(20)),'NULL')
            ) AS raw_payload,
            ISNULL(total_amount, 0.00) AS rejected_amount
        FROM #trips_eval
        WHERE dq_rule IS NOT NULL OR dup_rn > 1;

        TRUNCATE TABLE silver.tlc_green_trips;

        INSERT INTO silver.tlc_green_trips (
            vendor_id, pickup_datetime, dropoff_datetime, pickup_date, pickup_hour,
            trip_duration_min, store_and_fwd_flag, rate_code_id, pu_location_id, do_location_id,
            passenger_count, is_passenger_imputed, trip_distance_mi, is_zero_distance,
            fare_amount, extra, mta_tax, tip_amount, tolls_amount,
            improvement_surcharge, congestion_surcharge, cbd_congestion_fee, total_amount,
            payment_type_id, trip_type_id, is_flex_dispatch, tip_pct, is_high_tip
        )
        SELECT
            ISNULL(VendorID, -1) AS vendor_id,
            lpep_pickup_datetime,
            lpep_dropoff_datetime,
            CAST(lpep_pickup_datetime AS DATE) AS pickup_date,
            CAST(DATEPART(HOUR, lpep_pickup_datetime) AS TINYINT) AS pickup_hour,
            CAST(DATEDIFF(SECOND, lpep_pickup_datetime, lpep_dropoff_datetime) / 60.0 AS DECIMAL(8,2)) AS trip_duration_min,
            CASE UPPER(TRIM(ISNULL(store_and_fwd_flag, '')))
                WHEN 'Y' THEN 'Y'
                WHEN 'N' THEN 'N'
                ELSE 'U'
            END AS store_and_fwd_flag,
            CASE WHEN RatecodeID IN (1, 2, 3, 4, 5, 6) THEN RatecodeID ELSE 99 END AS rate_code_id,
            CASE WHEN PULocationID BETWEEN 1 AND 263 THEN PULocationID ELSE -1 END AS pu_location_id,
            CASE WHEN DOLocationID BETWEEN 1 AND 263 THEN DOLocationID ELSE -1 END AS do_location_id,
            CASE WHEN passenger_count BETWEEN 1 AND 9 THEN passenger_count ELSE 1 END AS passenger_count,
            CASE WHEN passenger_count BETWEEN 1 AND 9 THEN 0 ELSE 1 END AS is_passenger_imputed,
            CAST(trip_distance AS DECIMAL(10,2)) AS trip_distance_mi,
            CASE WHEN trip_distance = 0 THEN 1 ELSE 0 END AS is_zero_distance,
            CAST(fare_amount AS DECIMAL(10,2)),
            CAST(ISNULL(extra, 0.00) AS DECIMAL(10,2)),
            CAST(ISNULL(mta_tax, 0.00) AS DECIMAL(10,2)),
            CAST(CASE WHEN ISNULL(tip_amount, 0.00) < 0 THEN 0.00 ELSE ISNULL(tip_amount, 0.00) END AS DECIMAL(10,2)),
            CAST(ISNULL(tolls_amount, 0.00) AS DECIMAL(10,2)),
            CAST(ISNULL(improvement_surcharge, 0.00) AS DECIMAL(10,2)),
            CAST(ISNULL(congestion_surcharge, 0.00) AS DECIMAL(10,2)),
            CAST(ISNULL(cbd_congestion_fee, 0.00) AS DECIMAL(10,2)),
            CAST(total_amount AS DECIMAL(10,2)),
            CASE WHEN payment_type IN (1, 2, 3, 4, 5, 6) THEN payment_type ELSE 0 END AS payment_type_id,
            CASE WHEN trip_type IN (1, 2) THEN trip_type ELSE 2 END AS trip_type_id,
            CASE WHEN RatecodeID IS NULL AND payment_type IS NULL THEN 1 ELSE 0 END AS is_flex_dispatch,
            CAST(ROUND(CASE WHEN fare_amount > 0 AND ISNULL(tip_amount, 0.00) >= 0 THEN ISNULL(tip_amount, 0.00) / fare_amount ELSE 0.00 END, 4) AS DECIMAL(8,4)) AS tip_pct,
            CASE WHEN payment_type = 1 AND fare_amount > 0 AND (ISNULL(tip_amount, 0.00) / fare_amount) >= 0.15 THEN 1 ELSE 0 END AS is_high_tip
        FROM #trips_eval
        WHERE dq_rule IS NULL AND dup_rn = 1;

        DROP TABLE #trips_eval;

        SELECT @rows_loaded = COUNT(*),
               @tgt_sum     = ISNULL(SUM(total_amount), 0.00)
        FROM silver.tlc_green_trips;

        SELECT @rows_rej = COUNT(*),
               @rej_sum  = ISNULL(SUM(rejected_amount), 0.00)
        FROM etl.dwh_rejected_rows
        WHERE source_table = 'bronze.tlc_green_trips';

        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (
            batch_run_id, layer_name, procedure_name, table_name,
            rows_read, rows_rejected, rows_loaded,
            source_amount_sum, target_amount_sum, duration_sec, status
        )
        VALUES (
            @batch_run_id, 'silver', 'silver.load_silver', 'silver.tlc_green_trips',
            @rows_read, @rows_rej, @rows_loaded,
            @src_sum, @tgt_sum + @rej_sum, @dur, 'SUCCESS'
        );

        -- Guardar resumen por regla para trazabilidad histórica
        INSERT INTO etl.dwh_reject_summary_log (batch_run_id, source_table, rule_code, rule_description, rejected_count, rejected_amount)
        SELECT @batch_run_id, source_table, rule_code, MAX(rule_description), COUNT(*), ISNULL(SUM(rejected_amount), 0.00)
        FROM etl.dwh_rejected_rows
        GROUP BY source_table, rule_code;

        PRINT '>> silver.tlc_green_trips: leídas ' + CAST(@rows_read AS NVARCHAR)
            + ', cargadas ' + CAST(@rows_loaded AS NVARCHAR)
            + ', rechazadas ' + CAST(@rows_rej AS NVARCHAR)
            + ' | Cuadre USD (Origen - [Plata + Rech.]): ' + CAST(@src_sum - (@tgt_sum + @rej_sum) AS NVARCHAR);
        PRINT '================================================';
        PRINT 'Carga de la capa Plata completada en ' + CAST(DATEDIFF(SECOND, @batch_start, SYSDATETIME()) AS NVARCHAR) + ' s';
        PRINT '================================================';
    END TRY
    BEGIN CATCH
        DECLARE @errmsg NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status, error_message)
        VALUES (@batch_run_id, 'silver', 'silver.load_silver', 'ERROR_SILVER', 0, 0, 0, DATEDIFF(SECOND, @batch_start, SYSDATETIME()), 'FAILED', @errmsg);
        PRINT 'ERROR EN CAPA PLATA: ' + @errmsg;
        THROW;
    END CATCH
END;
GO
