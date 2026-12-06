# Modelo Semántico y Medidas DAX en Power BI (Capa Oro)

## 1. Conexión y Modo de Almacenamiento
* **Origen permitido (estricto):** SQL Server (`.\SQLEXPRESS`), base de datos `INF432_DW_GreenTaxi`, **únicamente vistas y tablas del esquema `gold`**. Queda prohibido conectarse a `bronze`, `silver` o `etl` desde Power BI.
* **Modo de conexión:** **Importar (Import Mode)** para garantizar respuestas instantáneas (<1 s) sobre ~3,9 millones de filas con compresión columnar VertiPaq, programación de actualización incremental/completa tras ejecutar `gold.load_gold` y disponibilidad completa de funciones de inteligencia de tiempo DAX (`SAMEPERIODLASTYEAR`).

---

## 2. Tablas del Modelo Estrella en Power BI y Relaciones

| Tabla (`gold`) | Tipo | Relación hacia `fact_trips` | Cardinalidad | Dirección | Estado |
|---|---|---|---|---|---|
| `gold.dim_date` | Dimensión | `dim_date[date_key]` → `fact_trips[date_key]` | `1 : *` | Única | **Activa** |
| `gold.dim_zone` | Dimensión *(role-playing)* | `dim_zone[zone_key]` → `fact_trips[pu_zone_key]` | `1 : *` | Única | **Activa (Origen)** |
| `gold.dim_zone` | Dimensión *(role-playing)* | `dim_zone[zone_key]` → `fact_trips[do_zone_key]` | `1 : *` | Única | **Inactiva (`USERELATIONSHIP`)** |
| `gold.dim_weather` | Dimensión | `dim_weather[weather_key]` → `fact_trips[weather_key]` | `1 : *` | Única | **Activa** |
| `gold.dim_vendor` | Dimensión *(SCD2)* | `dim_vendor[vendor_key]` → `fact_trips[vendor_key]` | `1 : *` | Única | **Activa** |
| `gold.dim_payment_type` | Dimensión | `dim_payment_type[payment_key]` → `fact_trips[payment_key]` | `1 : *` | Única | **Activa** |
| `gold.dim_rate_code` | Dimensión | `dim_rate_code[rate_code_key]` → `fact_trips[rate_code_key]` | `1 : *` | Única | **Activa** |
| `gold.ml_zone_segments` | Resultado Minería (k-means) | `dim_zone[zone_key]` → `ml_zone_segments[zone_key]` | `1 : 1` | Única | **Activa** |
| `gold.ml_forecast_monthly` | Resultado de pronóstico | Eje con su propia columna `ds` para incluir 2026 | — | — | Desconectada |
| `gold.ml_forecast_metrics` | Evaluación de Modelos | Tabla independiente de tarjetas KPI | — | — | Desconectada |
| `gold.ml_trip_tip_predictions` | Resultado Minería (Árbol) | Tabla analítica de scoring / reglas D3 | — | — | Auxiliar / filtro `pu_borough` |

> **Calendario.** La consulta de importación excluye la fila desconocida antes de cargar el calendario. Para usar inteligencia de tiempo clásica, marca `gold.dim_date` como tabla de fechas con `full_date` en Power BI Desktop. Usa `ml_forecast_monthly[ds]` para el pronóstico de 2026.

---

## 3. Catálogo de Medidas DAX Explícitas (`_Medidas`)

Crear una tabla dedicada `_Medidas` (Enter Data) y ocultar las columnas numéricas brutas de `fact_trips` para forzar agregación explícita:

### 3.1 Medidas Base de Operación y Facturación (D1, D2)
```dax
Total Viajes = COUNTROWS('gold fact_trips')

Total Pasajeros = SUM('gold fact_trips'[passenger_count])

Ingresos Totales USD = SUM('gold fact_trips'[total_amount])

Tarifa Base USD = SUM('gold fact_trips'[fare_amount])

Propinas Totales USD = SUM('gold fact_trips'[tip_amount])

Ticket Promedio USD = DIVIDE([Ingresos Totales USD], [Total Viajes], 0)

Distancia Total Millas = SUM('gold fact_trips'[trip_distance_mi])

Distancia Promedio mi = AVERAGE('gold fact_trips'[trip_distance_mi])

Duracion Promedio min = AVERAGE('gold fact_trips'[trip_duration_min])

Ingreso por Milla USD = DIVIDE([Ingresos Totales USD], [Distancia Total Millas], 0)
```

### 3.2 Inteligencia de Tiempo (D1)
```dax
Viajes Ano Anterior =
CALCULATE(
    [Total Viajes],
    SAMEPERIODLASTYEAR('gold dim_date'[full_date])
)

Variacion YoY Viajes % =
DIVIDE([Total Viajes] - [Viajes Ano Anterior], [Viajes Ano Anterior], BLANK())

Ingresos Ano Anterior =
CALCULATE(
    [Ingresos Totales USD],
    SAMEPERIODLASTYEAR('gold dim_date'[full_date])
)

Variacion YoY Ingresos % =
DIVIDE([Ingresos Totales USD] - [Ingresos Ano Anterior], [Ingresos Ano Anterior], BLANK())

Viajes en Dias Feriados =
CALCULATE([Total Viajes], 'gold dim_date'[is_holiday] = TRUE())

Viajes en Clima Adverso =
CALCULATE([Total Viajes], 'gold dim_weather'[is_adverse_weather] = TRUE())
```

### 3.3 Cobertura Territorial y Relación Inactiva Role-Playing (D2)
```dax
Viajes Como Destino =
CALCULATE(
    [Total Viajes],
    USERELATIONSHIP('gold fact_trips'[do_zone_key], 'gold dim_zone'[zone_key])
)

Ingresos Como Destino USD =
CALCULATE(
    [Ingresos Totales USD],
    USERELATIONSHIP('gold fact_trips'[do_zone_key], 'gold dim_zone'[zone_key])
)

Penetracion por 1k Hab Borough =
DIVIDE([Total Viajes] * 1000, MAX('gold dim_zone'[borough_pop_2020]), 0)

Pct Viajes Nocturnos =
DIVIDE(
    CALCULATE([Total Viajes], 'gold fact_trips'[pickup_hour] >= 20 || 'gold fact_trips'[pickup_hour] <= 5),
    [Total Viajes],
    0
)
```

### 3.4 Cobro Digital y Propina Alta >= 15% (D3)
```dax
Viajes con Tarjeta =
CALCULATE([Total Viajes], 'gold dim_payment_type'[payment_type_id] = 1)

Pct Adopcion Tarjeta =
DIVIDE([Viajes con Tarjeta], [Total Viajes], 0)

Viajes Propina Alta =
CALCULATE([Viajes con Tarjeta], 'gold fact_trips'[is_high_tip] = TRUE())

Tasa Propina Alta % =
DIVIDE([Viajes Propina Alta], [Viajes con Tarjeta], 0)

Propina Promedio Tarjeta USD =
CALCULATE(AVERAGE('gold fact_trips'[tip_amount]), 'gold dim_payment_type'[payment_type_id] = 1)
```

### 3.5 Pronósticos (Prophet / ARIMA) y Clasificación ML (D1, D3)
```dax
Viajes Reales Serie =
CALCULATE(MAX('gold ml_forecast_monthly'[y_actual]), 'gold ml_forecast_monthly'[target_metric] = "total_trips")

Pronostico Prophet Viajes =
CALCULATE(
    MAX('gold ml_forecast_monthly'[yhat]),
    'gold ml_forecast_monthly'[model_name] = "Prophet",
    'gold ml_forecast_monthly'[target_metric] = "total_trips"
)

Prophet IC95 Inferior =
CALCULATE(
    MAX('gold ml_forecast_monthly'[yhat_lower]),
    'gold ml_forecast_monthly'[model_name] = "Prophet",
    'gold ml_forecast_monthly'[target_metric] = "total_trips"
)

Prophet IC95 Superior =
CALCULATE(
    MAX('gold ml_forecast_monthly'[yhat_upper]),
    'gold ml_forecast_monthly'[model_name] = "Prophet",
    'gold ml_forecast_monthly'[target_metric] = "total_trips"
)

Pronostico ARIMA Viajes =
CALCULATE(
    MAX('gold ml_forecast_monthly'[yhat]),
    'gold ml_forecast_monthly'[model_name] = "ARIMA",
    'gold ml_forecast_monthly'[target_metric] = "total_trips"
)

Casos de prueba =
CALCULATE(COUNTROWS('gold ml_trip_tip_predictions'), 'gold ml_trip_tip_predictions'[dataset_split] = "test")

Exactitud en prueba =
DIVIDE(CALCULATE([Casos de prueba], 'gold ml_trip_tip_predictions'[is_correct] = TRUE()), [Casos de prueba])
```


Las medidas incorporadas al proyecto editable se encuentran en `INF432_PF_GXX_Informes.SemanticModel/model.bim`. Este catálogo incluye medidas auxiliares para ampliar el tablero. El índice por 1.000 habitantes debe mostrarse por distrito individual para evitar utilizar la población de un solo distrito como denominador del conjunto.
