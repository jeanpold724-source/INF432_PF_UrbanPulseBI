/*
===============================================================================
Script DDL: Tablas de control ETL y cuarentena (02_control_tables.sql)
===============================================================================
Propósito del script:
    Crea las tablas de auditoría y calidad de datos en el esquema 'etl':
      - etl.dwh_load_log           : cifras de control de cada capa y tabla
      - etl.dwh_rejected_rows      : registros enviados a cuarentena en Plata
      - etl.dwh_reject_summary_log : resumen histórico por regla y lote de carga
===============================================================================
*/
USE INF432_DW_GreenTaxi;
GO

IF OBJECT_ID('etl.dwh_load_log', 'U') IS NOT NULL
    DROP TABLE etl.dwh_load_log;
GO

CREATE TABLE etl.dwh_load_log (
    log_id            BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_run_id      UNIQUEIDENTIFIER NOT NULL,
    layer_name        NVARCHAR(20)     NOT NULL,
    procedure_name    NVARCHAR(100)    NOT NULL,
    table_name        NVARCHAR(100)    NOT NULL,
    rows_read         BIGINT           NULL,
    rows_rejected     BIGINT           NOT NULL DEFAULT 0,
    rows_loaded       BIGINT           NOT NULL DEFAULT 0,
    source_amount_sum DECIMAL(18,2)    NULL,
    target_amount_sum DECIMAL(18,2)    NULL,
    amount_diff       AS (ISNULL(source_amount_sum, 0.00) - ISNULL(target_amount_sum, 0.00)),
    duration_sec      INT              NOT NULL DEFAULT 0,
    status            NVARCHAR(20)     NOT NULL,
    error_message     NVARCHAR(MAX)    NULL,
    executed_at       DATETIME2        NOT NULL DEFAULT GETDATE()
);
GO

IF OBJECT_ID('etl.dwh_rejected_rows', 'U') IS NOT NULL
    DROP TABLE etl.dwh_rejected_rows;
GO

CREATE TABLE etl.dwh_rejected_rows (
    reject_id         BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_run_id      UNIQUEIDENTIFIER NOT NULL,
    source_table      NVARCHAR(100)    NOT NULL,
    source_row_num    BIGINT           NULL,
    rule_code         NVARCHAR(50)     NOT NULL,
    rule_description  NVARCHAR(255)    NOT NULL,
    raw_payload       NVARCHAR(500)    NULL,
    rejected_amount   DECIMAL(14,2)    NULL,
    rejected_at       DATETIME2        NOT NULL DEFAULT GETDATE()
);
GO

CREATE NONCLUSTERED INDEX IX_dwh_rejected_rule
    ON etl.dwh_rejected_rows (source_table, rule_code)
    INCLUDE (rejected_amount);
GO

IF OBJECT_ID('etl.dwh_reject_summary_log', 'U') IS NOT NULL
    DROP TABLE etl.dwh_reject_summary_log;
GO

CREATE TABLE etl.dwh_reject_summary_log (
    summary_id        BIGINT IDENTITY(1,1) PRIMARY KEY,
    batch_run_id      UNIQUEIDENTIFIER NOT NULL,
    source_table      NVARCHAR(100)    NOT NULL,
    rule_code         NVARCHAR(50)     NOT NULL,
    rule_description  NVARCHAR(255)    NOT NULL,
    rejected_count    BIGINT           NOT NULL,
    rejected_amount   DECIMAL(18,2)    NOT NULL DEFAULT 0.00,
    logged_at         DATETIME2        NOT NULL DEFAULT GETDATE()
);
GO

PRINT '>> Tablas de control ETL (etl.dwh_load_log, etl.dwh_rejected_rows, etl.dwh_reject_summary_log) creadas correctamente.';
GO
