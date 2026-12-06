/*
===============================================================================
Script Maestro de Instalación Inicial (sql/ejecutar_todo.sql)
===============================================================================
Uso recomendado en cualquier PC:
    powershell -ExecutionPolicy Bypass -File .\ejecutar_proyecto.ps1 -Modo Inicial
Uso directo en SQLCMD (usa rutas por defecto configuradas en bronze.load_bronze):
    python sql\01_bronze\00_preparar_staging_bronce.py
    sqlcmd -S ".\SQLEXPRESS" -E -b -f 65001 -i sql\ejecutar_todo.sql
===============================================================================
*/
:ON ERROR EXIT

PRINT '>>> [1/11] Inicializando base de datos y esquemas...';
:r sql\00_base_y_esquemas\01_init_database.sql

PRINT '>>> [2/11] Creando tablas de control y cuarentena en esquema etl...';
:r sql\00_base_y_esquemas\02_control_tables.sql

PRINT '>>> [3/11] Creando tablas DDL de capa Bronce...';
:r sql\01_bronze\01_ddl_bronze.sql

PRINT '>>> [4/11] Registrando procedimiento bronze.load_bronze...';
:r sql\01_bronze\02_proc_load_bronze.sql

PRINT '>>> [5/11] Creando tablas DDL de capa Plata...';
:r sql\02_silver\01_ddl_silver.sql

PRINT '>>> [6/11] Registrando procedimiento silver.load_silver...';
:r sql\02_silver\02_proc_load_silver.sql

PRINT '>>> [7/11] Creando modelo estrella, vistas y tablas ML de capa Oro...';
:r sql\03_gold\01_ddl_gold.sql

PRINT '>>> [8/11] Registrando procedimiento gold.load_gold...';
:r sql\03_gold\02_proc_load_gold.sql

PRINT '>>> [9/11] Ejecutando ETL completo (Bronce -> Plata -> Oro) [Corrida 1]...';
USE INF432_DW_GreenTaxi;
GO
:r sql\cargar_capas.sql

PRINT '>>> [10/11] Ejecutando validaciones de calidad Plata y Oro...';
:r sql\02_silver\03_quality_checks_silver.sql
:r sql\03_gold\03_quality_checks_gold.sql

PRINT '>>> [11/11] Ejecutando consultas analíticas OLAP / Ventana sobre Oro...';
:r sql\04_consultas\01_consultas_analiticas.sql

PRINT '===============================================================================';
PRINT 'RECONSTRUCCION COMPLETA DEL DATA WAREHOUSE FINALIZADA SIN ERRORES.';
PRINT '===============================================================================';
GO
