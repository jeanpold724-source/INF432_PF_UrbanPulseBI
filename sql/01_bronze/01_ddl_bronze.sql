/*
===============================================================================
Script DDL: Crear tablas de la capa Bronce (01_ddl_bronze.sql)
===============================================================================
Propósito del script:
    Crea las 5 tablas crudas en el esquema 'bronze' conservando exactamente los
    nombres de columnas y valores originales de las fuentes sin transformaciones.
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

IF OBJECT_ID('bronze.tlc_green_trips', 'U') IS NOT NULL
    DROP TABLE bronze.tlc_green_trips;
GO

CREATE TABLE bronze.tlc_green_trips (
    VendorID              INT           NULL,
    lpep_pickup_datetime  DATETIME2(0)  NULL,
    lpep_dropoff_datetime DATETIME2(0)  NULL,
    store_and_fwd_flag    NVARCHAR(10)  NULL,
    RatecodeID            INT           NULL,
    PULocationID          INT           NULL,
    DOLocationID          INT           NULL,
    passenger_count       INT           NULL,
    trip_distance         DECIMAL(14,2) NULL,
    fare_amount           DECIMAL(12,2) NULL,
    extra                 DECIMAL(10,2) NULL,
    mta_tax               DECIMAL(10,2) NULL,
    tip_amount            DECIMAL(10,2) NULL,
    tolls_amount          DECIMAL(10,2) NULL,
    ehail_fee             DECIMAL(10,2) NULL,
    improvement_surcharge DECIMAL(10,2) NULL,
    total_amount          DECIMAL(12,2) NULL,
    payment_type          INT           NULL,
    trip_type             INT           NULL,
    congestion_surcharge  DECIMAL(10,2) NULL,
    cbd_congestion_fee    DECIMAL(10,2) NULL
);
GO

IF OBJECT_ID('bronze.tlc_taxi_zones', 'U') IS NOT NULL
    DROP TABLE bronze.tlc_taxi_zones;
GO

CREATE TABLE bronze.tlc_taxi_zones (
    LocationID   INT           NULL,
    Borough      NVARCHAR(100) NULL,
    Zone         NVARCHAR(150) NULL,
    service_zone NVARCHAR(100) NULL
);
GO

IF OBJECT_ID('bronze.dcp_nyc_population', 'U') IS NOT NULL
    DROP TABLE bronze.dcp_nyc_population;
GO

CREATE TABLE bronze.dcp_nyc_population (
    age_group                      NVARCHAR(50)  NULL,
    borough                        NVARCHAR(50)  NULL,
    _1950                          BIGINT        NULL,
    _1950_boro_share_of_nyc_total  DECIMAL(6,2)  NULL,
    _1960                          BIGINT        NULL,
    _1960_boro_share_of_nyc_total  DECIMAL(6,2)  NULL,
    _1970                          BIGINT        NULL,
    _1970_boro_share_of_nyc_total  DECIMAL(6,2)  NULL,
    _1980                          BIGINT        NULL,
    _1980_boro_share_of_nyc_total  DECIMAL(6,2)  NULL,
    _1990                          BIGINT        NULL,
    _1990_boro_share_of_nyc_total  DECIMAL(6,2)  NULL,
    _2000                          BIGINT        NULL,
    _2000_boro_share_of_nyc_total  DECIMAL(6,2)  NULL,
    _2010                          BIGINT        NULL,
    _2010_boro_share_of_nyc_total  DECIMAL(6,2)  NULL,
    _2020                          BIGINT        NULL,
    _2020_boro_share_of_nyc_total  DECIMAL(6,2)  NULL,
    _2030                          BIGINT        NULL,
    _2030_boro_share_of_nyc_total  DECIMAL(6,2)  NULL,
    _2040                          BIGINT        NULL,
    _2040_boro_share_of_nyc_total  DECIMAL(6,2)  NULL
);
GO

IF OBJECT_ID('bronze.openmeteo_nyc_weather', 'U') IS NOT NULL
    DROP TABLE bronze.openmeteo_nyc_weather;
GO

CREATE TABLE bronze.openmeteo_nyc_weather (
    [time]              DATE          NULL,
    temperature_2m_max  DECIMAL(6,2)  NULL,
    temperature_2m_min  DECIMAL(6,2)  NULL,
    precipitation_sum   DECIMAL(8,2)  NULL,
    rain_sum            DECIMAL(8,2)  NULL,
    snowfall_sum        DECIMAL(8,2)  NULL,
    wind_speed_10m_max  DECIMAL(8,2)  NULL
);
GO

IF OBJECT_ID('bronze.nager_us_holidays', 'U') IS NOT NULL
    DROP TABLE bronze.nager_us_holidays;
GO

CREATE TABLE bronze.nager_us_holidays (
    [date]       DATE          NULL,
    localName    NVARCHAR(150) NULL,
    [name]       NVARCHAR(150) NULL,
    countryCode  NVARCHAR(10)  NULL,
    [fixed]      NVARCHAR(10)  NULL,
    [global]     NVARCHAR(10)  NULL,
    counties     NVARCHAR(500) NULL,
    launchYear   NVARCHAR(20)  NULL,
    [types]      NVARCHAR(100) NULL
);
GO

PRINT '>> Tablas DDL de la capa Bronce creadas correctamente.';
GO
