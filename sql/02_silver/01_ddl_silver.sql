/*
===============================================================================
Script DDL: Crear tablas de la capa Plata (01_ddl_silver.sql)
===============================================================================
Propósito del script:
    Crea una tabla limpia y tipada en 'silver' por cada tabla de 'bronze',
    agregando columnas derivadas, banderas de calidad y dwh_create_date.
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

IF OBJECT_ID('silver.tlc_taxi_zones', 'U') IS NOT NULL
    DROP TABLE silver.tlc_taxi_zones;
GO

CREATE TABLE silver.tlc_taxi_zones (
    location_id     INT           NOT NULL PRIMARY KEY,
    borough         NVARCHAR(60)  NOT NULL,
    zone_name       NVARCHAR(120) NOT NULL,
    service_zone    NVARCHAR(60)  NOT NULL,
    is_known_zone   BIT           NOT NULL,
    dwh_create_date DATETIME2     NOT NULL DEFAULT GETDATE()
);
GO

IF OBJECT_ID('silver.dcp_nyc_population', 'U') IS NOT NULL
    DROP TABLE silver.dcp_nyc_population;
GO

CREATE TABLE silver.dcp_nyc_population (
    borough             NVARCHAR(60) NOT NULL PRIMARY KEY,
    pop_2010            BIGINT       NOT NULL,
    pop_2020            BIGINT       NOT NULL,
    pop_2030_proj       BIGINT       NOT NULL,
    share_2020_pct      DECIMAL(6,2) NOT NULL,
    growth_10_20_pct    DECIMAL(6,2) NOT NULL,
    dwh_create_date     DATETIME2    NOT NULL DEFAULT GETDATE()
);
GO

IF OBJECT_ID('silver.openmeteo_nyc_weather', 'U') IS NOT NULL
    DROP TABLE silver.openmeteo_nyc_weather;
GO

CREATE TABLE silver.openmeteo_nyc_weather (
    weather_date       DATE         NOT NULL PRIMARY KEY,
    temp_max_c         DECIMAL(5,2) NOT NULL,
    temp_min_c         DECIMAL(5,2) NOT NULL,
    temp_avg_c         DECIMAL(5,2) NOT NULL,
    precipitation_mm   DECIMAL(7,2) NOT NULL,
    rain_mm            DECIMAL(7,2) NOT NULL,
    snowfall_cm        DECIMAL(7,2) NOT NULL,
    wind_max_kmh       DECIMAL(6,2) NOT NULL,
    weather_condition  NVARCHAR(30) NOT NULL,
    is_adverse_weather BIT          NOT NULL,
    dwh_create_date    DATETIME2    NOT NULL DEFAULT GETDATE()
);
GO

IF OBJECT_ID('silver.nager_us_holidays', 'U') IS NOT NULL
    DROP TABLE silver.nager_us_holidays;
GO

CREATE TABLE silver.nager_us_holidays (
    holiday_date     DATE          NOT NULL PRIMARY KEY,
    holiday_name     NVARCHAR(150) NOT NULL,
    is_global_us     BIT           NOT NULL,
    is_ny_applicable BIT           NOT NULL,
    holiday_type     NVARCHAR(50)  NOT NULL,
    dwh_create_date  DATETIME2     NOT NULL DEFAULT GETDATE()
);
GO

IF OBJECT_ID('silver.tlc_green_trips', 'U') IS NOT NULL
    DROP TABLE silver.tlc_green_trips;
GO

CREATE TABLE silver.tlc_green_trips (
    trip_silver_id        BIGINT        IDENTITY(1,1) PRIMARY KEY,
    vendor_id             INT           NOT NULL,
    pickup_datetime       DATETIME2(0)  NOT NULL,
    dropoff_datetime      DATETIME2(0)  NOT NULL,
    pickup_date           DATE          NOT NULL,
    pickup_hour           TINYINT       NOT NULL,
    trip_duration_min     DECIMAL(8,2)  NOT NULL,
    store_and_fwd_flag    CHAR(1)       NOT NULL,
    rate_code_id          INT           NOT NULL,
    pu_location_id        INT           NOT NULL,
    do_location_id        INT           NOT NULL,
    passenger_count       INT           NOT NULL,
    is_passenger_imputed  BIT           NOT NULL,
    trip_distance_mi      DECIMAL(10,2) NOT NULL,
    is_zero_distance      BIT           NOT NULL,
    fare_amount           DECIMAL(10,2) NOT NULL,
    extra                 DECIMAL(10,2) NOT NULL,
    mta_tax               DECIMAL(10,2) NOT NULL,
    tip_amount            DECIMAL(10,2) NOT NULL,
    tolls_amount          DECIMAL(10,2) NOT NULL,
    improvement_surcharge DECIMAL(10,2) NOT NULL,
    congestion_surcharge  DECIMAL(10,2) NOT NULL,
    cbd_congestion_fee    DECIMAL(10,2) NOT NULL,
    total_amount          DECIMAL(10,2) NOT NULL,
    payment_type_id       INT           NOT NULL,
    trip_type_id          INT           NOT NULL,
    is_flex_dispatch      BIT           NOT NULL,
    tip_pct               DECIMAL(8,4)  NOT NULL,
    is_high_tip           BIT           NOT NULL,
    dwh_create_date       DATETIME2     NOT NULL DEFAULT GETDATE()
);
GO

PRINT '>> Tablas DDL de la capa Plata creadas correctamente.';
GO
