:ON ERROR EXIT
USE INF432_DW_GreenTaxi;
GO

:r sql\01_bronze\02_proc_load_bronze.sql
:r sql\03_gold\02_proc_load_gold.sql
:r sql\cargar_capas.sql
:r sql\02_silver\03_quality_checks_silver.sql
:r sql\03_gold\03_quality_checks_gold.sql
