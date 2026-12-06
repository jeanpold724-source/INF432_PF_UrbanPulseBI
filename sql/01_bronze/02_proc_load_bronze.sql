/*
===============================================================================
Procedimiento almacenado: Cargar la capa Bronce (02_proc_load_bronze.sql)
===============================================================================
Propósito del script:
    Carga de forma idempotente (TRUNCATE + BULK INSERT) las 5 fuentes crudas en
    el esquema 'bronze' y registra filas, montos y duración en etl.dwh_load_log.

Ejemplo de uso:
    EXEC bronze.load_bronze @staging_dir=N'C:\proyecto\data\staging_bronze',
                          @zones_csv=N'C:\proyecto\data\raw\catalogs\taxi_zone_lookup.csv';
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

CREATE OR ALTER PROCEDURE bronze.load_bronze
    @staging_dir  NVARCHAR(500) = N'c:\universidad MATERIAS\SEMESTRE 8\Soporte para la toma de decisiones\Soporte para la toma decisciones\INF432_PF_UrbanPulseBI\data\staging_bronze',
    @zones_csv    NVARCHAR(500) = N'c:\universidad MATERIAS\SEMESTRE 8\Soporte para la toma de decisiones\Soporte para la toma decisciones\INF432_PF_UrbanPulseBI\data\raw\catalogs\taxi_zone_lookup.csv',
    @batch_run_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF NULLIF(LTRIM(RTRIM(@staging_dir)), N'') IS NULL
        OR NULLIF(LTRIM(RTRIM(@zones_csv)), N'') IS NULL
        THROW 51002, N'Indique las rutas de los CSV accesibles para SQL Server.', 1;
    IF @batch_run_id IS NULL SET @batch_run_id = NEWID();

    DECLARE @batch_start DATETIME2 = SYSDATETIME();
    DECLARE @t_start     DATETIME2;
    DECLARE @rows        BIGINT;
    DECLARE @sum_amt     DECIMAL(18,2);
    DECLARE @dur         INT;
    DECLARE @sql         NVARCHAR(MAX);
    DECLARE @path        NVARCHAR(600);

    BEGIN TRY
        PRINT '================================================';
        PRINT 'Cargando la capa Bronce (Origen -> bronze)';
        PRINT '================================================';

        -- 1. bronze.tlc_taxi_zones (desde data/raw/catalogs/taxi_zone_lookup.csv)
        SET @t_start = SYSDATETIME();
        TRUNCATE TABLE bronze.tlc_taxi_zones;
        SET @sql = N'BULK INSERT bronze.tlc_taxi_zones FROM ''' + REPLACE(@zones_csv, '''', '''''') + N''' WITH (FORMAT=''CSV'', FIRSTROW=2, CODEPAGE=''65001'', TABLOCK);';
        EXEC sp_executesql @sql;
        SELECT @rows = COUNT(*) FROM bronze.tlc_taxi_zones;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, source_amount_sum, target_amount_sum, duration_sec, status)
        VALUES (@batch_run_id, 'bronze', 'bronze.load_bronze', 'bronze.tlc_taxi_zones', @rows, 0, @rows, NULL, NULL, @dur, 'SUCCESS');
        PRINT '>> bronze.tlc_taxi_zones cargada: ' + CAST(@rows AS NVARCHAR) + ' filas (' + CAST(@dur AS NVARCHAR) + ' s)';

        -- 2. bronze.dcp_nyc_population
        SET @t_start = SYSDATETIME();
        TRUNCATE TABLE bronze.dcp_nyc_population;
        SET @path = @staging_dir + N'\dcp_nyc_population_raw.csv';
        SET @sql = N'BULK INSERT bronze.dcp_nyc_population FROM ''' + REPLACE(@path, '''', '''''') + N''' WITH (FORMAT=''CSV'', FIRSTROW=2, CODEPAGE=''65001'', TABLOCK);';
        EXEC sp_executesql @sql;
        SELECT @rows = COUNT(*) FROM bronze.dcp_nyc_population;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, source_amount_sum, target_amount_sum, duration_sec, status)
        VALUES (@batch_run_id, 'bronze', 'bronze.load_bronze', 'bronze.dcp_nyc_population', @rows, 0, @rows, NULL, NULL, @dur, 'SUCCESS');
        PRINT '>> bronze.dcp_nyc_population cargada: ' + CAST(@rows AS NVARCHAR) + ' filas (' + CAST(@dur AS NVARCHAR) + ' s)';

        -- 3. bronze.openmeteo_nyc_weather
        SET @t_start = SYSDATETIME();
        TRUNCATE TABLE bronze.openmeteo_nyc_weather;
        SET @path = @staging_dir + N'\openmeteo_nyc_weather_raw.csv';
        SET @sql = N'BULK INSERT bronze.openmeteo_nyc_weather FROM ''' + REPLACE(@path, '''', '''''') + N''' WITH (FORMAT=''CSV'', FIRSTROW=2, CODEPAGE=''65001'', TABLOCK);';
        EXEC sp_executesql @sql;
        SELECT @rows = COUNT(*) FROM bronze.openmeteo_nyc_weather;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, source_amount_sum, target_amount_sum, duration_sec, status)
        VALUES (@batch_run_id, 'bronze', 'bronze.load_bronze', 'bronze.openmeteo_nyc_weather', @rows, 0, @rows, NULL, NULL, @dur, 'SUCCESS');
        PRINT '>> bronze.openmeteo_nyc_weather cargada: ' + CAST(@rows AS NVARCHAR) + ' filas (' + CAST(@dur AS NVARCHAR) + ' s)';

        -- 4. bronze.nager_us_holidays
        SET @t_start = SYSDATETIME();
        TRUNCATE TABLE bronze.nager_us_holidays;
        SET @path = @staging_dir + N'\nager_us_holidays_raw.csv';
        SET @sql = N'BULK INSERT bronze.nager_us_holidays FROM ''' + REPLACE(@path, '''', '''''') + N''' WITH (FORMAT=''CSV'', FIRSTROW=2, CODEPAGE=''65001'', TABLOCK);';
        EXEC sp_executesql @sql;
        SELECT @rows = COUNT(*) FROM bronze.nager_us_holidays;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, source_amount_sum, target_amount_sum, duration_sec, status)
        VALUES (@batch_run_id, 'bronze', 'bronze.load_bronze', 'bronze.nager_us_holidays', @rows, 0, @rows, NULL, NULL, @dur, 'SUCCESS');
        PRINT '>> bronze.nager_us_holidays cargada: ' + CAST(@rows AS NVARCHAR) + ' filas (' + CAST(@dur AS NVARCHAR) + ' s)';

        -- 5. bronze.tlc_green_trips
        SET @t_start = SYSDATETIME();
        TRUNCATE TABLE bronze.tlc_green_trips;
        SET @path = @staging_dir + N'\tlc_green_trips_raw.csv';
        SET @sql = N'BULK INSERT bronze.tlc_green_trips FROM ''' + REPLACE(@path, '''', '''''') + N''' WITH (FORMAT=''CSV'', FIRSTROW=2, CODEPAGE=''65001'', TABLOCK);';
        EXEC sp_executesql @sql;
        SELECT @rows = COUNT(*), @sum_amt = ISNULL(SUM(total_amount), 0.00) FROM bronze.tlc_green_trips;
        SET @dur = DATEDIFF(SECOND, @t_start, SYSDATETIME());
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, source_amount_sum, target_amount_sum, duration_sec, status)
        VALUES (@batch_run_id, 'bronze', 'bronze.load_bronze', 'bronze.tlc_green_trips', @rows, 0, @rows, @sum_amt, @sum_amt, @dur, 'SUCCESS');
        PRINT '>> bronze.tlc_green_trips cargada: ' + CAST(@rows AS NVARCHAR) + ' filas | Total USD: ' + CAST(@sum_amt AS NVARCHAR) + ' (' + CAST(@dur AS NVARCHAR) + ' s)';

        PRINT '================================================';
        PRINT 'Carga de la capa Bronce completada en ' + CAST(DATEDIFF(SECOND, @batch_start, SYSDATETIME()) AS NVARCHAR) + ' s';
        PRINT '================================================';
    END TRY
    BEGIN CATCH
        DECLARE @errmsg NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.dwh_load_log (batch_run_id, layer_name, procedure_name, table_name, rows_read, rows_rejected, rows_loaded, duration_sec, status, error_message)
        VALUES (@batch_run_id, 'bronze', 'bronze.load_bronze', 'ERROR_BRONZE', 0, 0, 0, DATEDIFF(SECOND, @batch_start, SYSDATETIME()), 'FAILED', @errmsg);
        PRINT 'ERROR EN CAPA BRONCE: ' + @errmsg;
        THROW;
    END CATCH
END;
GO
