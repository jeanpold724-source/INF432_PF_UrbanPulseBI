USE INF432_DW_GreenTaxi;
GO

DECLARE @lote UNIQUEIDENTIFIER = NEWID();

EXEC bronze.load_bronze @batch_run_id=@lote;
EXEC silver.load_silver @batch_run_id=@lote;
EXEC gold.load_gold   @batch_run_id=@lote;
GO
