[CmdletBinding()]
param(
    [ValidateSet('Inicial', 'Actualizar', 'Validar', 'Mineria')]
    [string]$Modo = 'Inicial',
    [string]$Servidor = '.\SQLEXPRESS',
    [string]$Python = 'python'
)

$ErrorActionPreference = 'Stop'
$raiz = $PSScriptRoot
$rutaSql = $raiz.Replace("'", "''")
Push-Location -LiteralPath $raiz
try {
    if ($Modo -eq 'Mineria') {
        $env:INF432_SQL_SERVER = $Servidor
        $kernelOk = $false
        try {
            & $Python -m ipykernel install --sys-prefix --name inf432 --display-name INF432 2>$null
            if ($LASTEXITCODE -eq 0) { $kernelOk = $true }
        } catch { }
        if (-not $kernelOk) {
            & $Python -m ipykernel install --user --name inf432 --display-name INF432
            if ($LASTEXITCODE -ne 0) { throw 'No se pudo registrar el kernel de Python de INF432.' }
        }
        $notebooks = @(
            'mineria/01_prophet.ipynb',
            'mineria/02_arima_y_comparacion.ipynb',
            'mineria/03_kmeans_zonas.ipynb',
            'mineria/04_arbol_decision_propinas.ipynb'
        )
        foreach ($notebook in $notebooks) {
            & $Python -m jupyter nbconvert --to notebook --execute --inplace '--ExecutePreprocessor.kernel_name=inf432' '--ExecutePreprocessor.timeout=1200' $notebook
            if ($LASTEXITCODE -ne 0) { throw "Falló la ejecución de $notebook." }
        }
        return
    }

    $sqlcmd = (Get-Command sqlcmd -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source

    if ($Modo -eq 'Validar') {
        & $sqlcmd -S $Servidor -E -b -f 65001 -i 'sql\validar_resultados.sql'
        if ($LASTEXITCODE -ne 0) { throw 'Falló SQL Server al ejecutar sql\validar_resultados.sql.' }
        return
    }

    & $Python 'sql/01_bronze/00_preparar_staging_bronce.py'
    if ($LASTEXITCODE -ne 0) { throw 'Falló la preparación de los CSV.' }

    if ($Modo -eq 'Inicial') {
        $initScripts = @(
            'sql\00_base_y_esquemas\01_init_database.sql',
            'sql\00_base_y_esquemas\02_control_tables.sql',
            'sql\01_bronze\01_ddl_bronze.sql',
            'sql\01_bronze\02_proc_load_bronze.sql',
            'sql\02_silver\01_ddl_silver.sql',
            'sql\02_silver\02_proc_load_silver.sql',
            'sql\03_gold\01_ddl_gold.sql',
            'sql\03_gold\02_proc_load_gold.sql'
        )
        foreach ($sc in $initScripts) {
            & $sqlcmd -S $Servidor -E -b -f 65001 -i $sc
            if ($LASTEXITCODE -ne 0) { throw "Falló SQL Server en $sc." }
        }
    } else {
        foreach ($sc in @('sql\01_bronze\02_proc_load_bronze.sql', 'sql\03_gold\02_proc_load_gold.sql')) {
            & $sqlcmd -S $Servidor -E -b -f 65001 -i $sc
            if ($LASTEXITCODE -ne 0) { throw "Falló SQL Server en $sc." }
        }
    }

    $cargaQuery = @"
USE INF432_DW_GreenTaxi;
DECLARE @lote UNIQUEIDENTIFIER = NEWID();
EXEC bronze.load_bronze
    @staging_dir = N'$rutaSql\data\staging_bronze',
    @zones_csv   = N'$rutaSql\data\raw\catalogs\taxi_zone_lookup.csv',
    @batch_run_id = @lote;
EXEC silver.load_silver @batch_run_id = @lote;
EXEC gold.load_gold   @batch_run_id = @lote;
"@
    & $sqlcmd -S $Servidor -E -b -f 65001 -Q $cargaQuery
    if ($LASTEXITCODE -ne 0) { throw 'Falló SQL Server durante la carga Bronce -> Plata -> Oro.' }

    $postScripts = if ($Modo -eq 'Inicial') {
        @('sql\02_silver\03_quality_checks_silver.sql', 'sql\03_gold\03_quality_checks_gold.sql', 'sql\04_consultas\01_consultas_analiticas.sql')
    } else {
        @('sql\02_silver\03_quality_checks_silver.sql', 'sql\03_gold\03_quality_checks_gold.sql')
    }
    foreach ($sc in $postScripts) {
        & $sqlcmd -S $Servidor -E -b -f 65001 -i $sc
        if ($LASTEXITCODE -ne 0) { throw "Falló SQL Server en $sc." }
    }
} finally {
    Pop-Location
}
