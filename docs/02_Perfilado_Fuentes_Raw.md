# Perfilado Inicial de Fuentes Crudas (Pre-Carga ETL)

Resultados obtenidos directamente mediante perfilado en Python sobre los archivos originales almacenados en `data/raw/`.

## 1. Inventario de archivos fuente

| Fuente | Archivo(s) | Filas crudas | Columnas | Período / Cobertura |
|---|---|---:|---:|---|
| NYC TLC Green Taxi | `data/raw/trips/green_tripdata_2021-01.parquet` .. `2025-12.parquet` (60 archivos) | **3 947 810** | 20 (2021–2024) / 21 (2025) | 2021-01-01 a 2025-12-31 (60 meses) |
| NYC TLC Taxi Zones | `data/raw/catalogs/taxi_zone_lookup.csv` | **265** | 4 | Catálogo vigente NYC |
| NYC DCP Population | `data/raw/catalogs/nyc_population_borough.json` | **6** | 22 | Censos 1950–2020 y proy. 2030–2040 |
| Open-Meteo Weather | `data/raw/weather/nyc_weather_2021_2025.json` | **1 826** | 7 (diarias) | 2021-01-01 a 2025-12-31 (0 nulos) |
| Nager.Date Holidays | `data/raw/holidays/us_holidays_2021_2025.json` | **85** (65 US-NY) | 9 | Años 2021 a 2025 |

## 2. Hallazgos reales de calidad de datos (medidos sobre los 3 947 810 registros)

| Problema detectado | Conteo real | Tratamiento definido para Capa Plata (`silver`) |
|---|---:|---|
| **Evolución de esquema en 2025** (`cbd_congestion_fee`) | 3 360 259 nulos (2021–2024 sin columna + nulos en 2025) | Columna incluida en Bronce y Plata; `ISNULL(cbd_congestion_fee, 0.00)` en Plata con bandera `has_cbd_fee`. |
| **Columna `ehail_fee` completamente nula** | 3 947 810 (100 %) | Se conserva cruda en Bronce; en Plata se estandariza a `0.00` (o se documenta su ausencia histórica). |
| **Fechas fuera de rango (`< 2021-01-01` o `> 2025-12-31`)** | **64** | **Rechazo / Cuarentena:** se insertan en `etl.dwh_rejected_rows` con regla `DQ_TRP_DATE_RANGE` y se excluyen de Plata. |
| **Hora de fin menor o igual al inicio (`dropoff <= pickup`)** | **6 320** | **Rechazo / Cuarentena:** `etl.dwh_rejected_rows` con regla `DQ_TRP_BAD_DURATION`. |
| **Duración extrema imposible (`> 720 min` / 12 horas)** | **12 735** | **Rechazo / Cuarentena:** `etl.dwh_rejected_rows` con regla `DQ_TRP_EXTREME_DURATION` (taxímetros olvidados encendidos). |
| **Tarifas o importes totales inválidos (`fare_amount <= 0` o `total_amount <= 0`)** | **18 982** (`fare<=0`) / **16 515** (`total<=0`) | **Rechazo / Cuarentena:** `etl.dwh_rejected_rows` con regla `DQ_TRP_NONPOSITIVE_AMOUNT` (reembolsos/disputas/errores no forman ingreso operativo válido). |
| **Distancias inválidas (`trip_distance <= 0` o `> 200 mi`)** | **188 400** (`<=0`) / **3 961** (`>200`) | Viajes `> 200 mi` van a cuarentena (`DQ_TRP_EXTREME_DISTANCE`); viajes con `dist = 0` pero tarifa positiva se analizan/etiquetan (o rechazan según regla estricta documentada — verificaremos impacto en el perfilado detallado). |
| **Zonas desconocidas o fuera de NYC (`LocationID` 264 y 265)** | **13 783** (origen) / **49 123** (destino) | Mapean al miembro desconocido (`zone_key = -1`) o filas limpiadas en `dim_zone` (donde `264` tenía `NaN` en `Zone`/`service_zone` y `265` tenía `NaN` en `Borough`). |
| **Nulos masivos en viajes Flex Fare / Despacho LPEP (`passenger_count`, `RatecodeID`, `payment_type`, `trip_type`)** | **632 595** | No se rechazan porque tienen fechas, zonas y montos válidos (~16 % de la facturación): se estandarizan en Plata a `passenger_count = 1` (o NULL preservado + flag `is_flex_dispatch`), `RatecodeID = 99` (`No informado`), `payment_type = 0` (`Flex Fare / App`), `trip_type = 2` (`Despacho`). |
| **Nuevo proveedor tecnológico en 2025 (`VendorID = 6`) y `VendorID = 5`** | Presentes en `vendors: [1, 2, 5, 6]` | Se modelan en `dim_vendor` con **SCD Tipo 2** y manejo de vigencias. |
| **Totales financieros crudos de control (Bronce)** | `total_amount`: **$91 519 860,73** <br>`fare_amount`: **$71 617 203,91** <br>`tip_amount`: **$8 019 492,78** | Base para cuadrar cifras de control Bronce = Plata + Rechazadas, y Plata = Oro. |
