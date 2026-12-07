/*
===============================================================================
Script DDL: Inicialización de la base de datos y esquemas (01_init_database.sql)
===============================================================================
Propósito del script:
    Crea desde cero la base de datos 'INF432_DW_GreenTaxi' y los esquemas de
    la arquitectura medallón + control ETL:
      - bronze : datos crudos tal como llegan de las fuentes
      - silver : datos limpios, tipados, estandarizados y sin duplicados
      - gold   : modelo dimensional estrella físico, agregados y salidas ML
      - etl    : bitácora de cargas (dwh_load_log) y cuarentena (dwh_rejected_rows)

Advertencia:
    Si la base ya existe, se cancela la instalación inicial.
===============================================================================
*/
USE master;


GO
IF EXISTS (SELECT 1
           FROM   sys.databases
           WHERE  name = 'INF432_DW_GreenTaxi')
    BEGIN
        THROW 51001, N'La base ya existe. Use el modo Actualizar para volver a cargar el corte.', 1;
    END


GO
CREATE DATABASE INF432_DW_GreenTaxi;


GO
ALTER DATABASE INF432_DW_GreenTaxi
    SET RECOVERY SIMPLE;


GO
USE INF432_DW_GreenTaxi;


GO
CREATE SCHEMA bronze;


GO
CREATE SCHEMA silver;


GO
CREATE SCHEMA gold;


GO
CREATE SCHEMA etl;


GO
PRINT '>> Base de datos INF432_DW_GreenTaxi y esquemas (bronze, silver, gold, etl) creados correctamente.';