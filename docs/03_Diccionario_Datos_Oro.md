# Diccionario de Datos · Capa Oro (`gold`)

> **Base de datos:** `INF432_DW_GreenTaxi` · **Esquema:** `gold`  
> **Arquitectura:** Esquema Estrella conformado (1 tabla de hechos atómica + 6 dimensiones conformadas + 1 tabla agregada mensual + 3 vistas de minería + 4 tablas de resultados ML).

---

## 1. Tabla de Hechos Central: `gold.fact_trips`
* **Grano:** Una fila por viaje limpio y completado en NYC Green Taxi (2021–2025).
* **Clave primaria:** `trip_key` (`BIGINT IDENTITY(1,1)`).
* **Trazabilidad:** `trip_silver_id` → `silver.tlc_green_trips`.

| Columna | Tipo SQL | Rol | Descripción y regla de negocio |
|---|---|---|---|
| `trip_key` | `BIGINT` PK | Clave subrogada | Identificador único del viaje en la capa Oro |
| `trip_silver_id` | `BIGINT` | Trazabilidad | Clave proveniente de `silver.tlc_green_trips` |
| `date_key` | `INT` FK | Clave foránea | Referencia a `gold.dim_date(date_key)` (`YYYYMMDD` o `-1`) |
| `pu_zone_key` | `INT` FK | FK *role-playing* | Zona de origen (`gold.dim_zone`), relación activa |
| `do_zone_key` | `INT` FK | FK *role-playing* | Zona de destino (`gold.dim_zone`), relación inactiva en BI (`USERELATIONSHIP`) |
| `weather_key` | `INT` FK | Clave foránea | Condición meteorológica del día (`gold.dim_weather`) |
| `vendor_key` | `INT` FK | Clave foránea SCD2 | Proveedor vigente en la fecha del viaje (`gold.dim_vendor`) |
| `payment_key` | `INT` FK | Clave foránea | Medio de pago (`gold.dim_payment_type`) |
| `rate_code_key` | `INT` FK | Clave foránea | Tipo de tarifa (`gold.dim_rate_code`) |
| `pickup_datetime` | `DATETIME2(0)` | Degenerada | Fecha y hora exacta de recogida |
| `pickup_hour` | `TINYINT` | Degenerada | Hora del día (`0`–`23`) |
| `trip_type_id` | `TINYINT` | Degenerada | `1` = Street-hail, `2` = Dispatch / Despacho |
| `is_flex_dispatch` | `BIT` | Indicador | `1` si corresponde a despacho Flex Fare (`RatecodeID` y `payment_type` nulos en origen) |
| `store_and_fwd_flag` | `CHAR(1)` | Indicador | `Y`, `N`, o `U` (desconocido) |
| `is_passenger_imputed` | `BIT` | Indicador | `1` si `passenger_count` era nulo/cero en origen y se imputó a `1` |
| `is_zero_distance` | `BIT` | Indicador | `1` si `trip_distance_mi = 0` (p. ej. tarifa negociada o espera) |
| `is_high_tip` | `BIT` | Indicador objetivo D3 | `1` cuando `payment_type_id = 1` (tarjeta) y `tip_amount / fare_amount >= 0.15` |
| `trip_count` | `TINYINT` | Medida aditiva | Constante `1` para agregación de conteos en SQL/BI |
| `passenger_count` | `TINYINT` | Medida | Número de pasajeros registrados (`1`–`9`) |
| `trip_duration_min` | `DECIMAL(8,2)` | Medida | Duración efectiva en minutos (`(0, 720]`) |
| `trip_distance_mi` | `DECIMAL(10,2)` | Medida aditiva | Distancia recorrida en millas (`[0, 200]`) |
| `fare_amount` | `DECIMAL(10,2)` | Medida aditiva | Tarifa base de taxímetro en USD (`> 0`) |
| `extra_amount` | `DECIMAL(10,2)` | Medida aditiva | Recargos por hora pico / nocturno en USD |
| `mta_tax` | `DECIMAL(10,2)` | Medida aditiva | Impuesto MTA en USD |
| `tip_amount` | `DECIMAL(10,2)` | Medida aditiva | Propina electrónica registrada en USD |
| `tolls_amount` | `DECIMAL(10,2)` | Medida aditiva | Peajes pagados durante el viaje en USD |
| `improvement_surcharge` | `DECIMAL(10,2)` | Medida aditiva | Recargo por mejora regulatoria TLC en USD |
| `congestion_surcharge` | `DECIMAL(10,2)` | Medida aditiva | Recargo estatal por congestión en Manhattan sur |
| `cbd_congestion_fee` | `DECIMAL(10,2)` | Medida aditiva | Tarifa de congestión CBD (introducida en 2025) en USD |
| `total_amount` | `DECIMAL(10,2)` | Medida aditiva | Monto total facturado en USD (`> 0`) |
| `tip_pct` | `DECIMAL(8,4)` | Medida no aditiva | Razón `tip_amount / fare_amount` calculada por viaje |

---

## 2. Dimensiones Conformadas (incluyendo Miembro Desconocido `-1`)

### 2.1 `gold.dim_date` (Generada 2021–2025 + Feriados US-NY · SCD1)
| Columna | Tipo | Descripción |
|---|---|---|
| `date_key` | `INT` PK | Clave entera `YYYYMMDD` (`-1` = Desconocido `'1900-01-01'`) |
| `full_date` | `DATE` UNIQUE | Fecha calendario completa |
| `year_num`, `quarter_num`, `quarter_label` | `SMALLINT`, `TINYINT`, `NVARCHAR(10)` | Año (`2021`–`2025`), trimestre (`1`–`4`) y etiqueta `YYYY-Qn` |
| `month_num`, `month_name_es`, `year_month`, `month_start_date` | `TINYINT`, `NVARCHAR(20)`, `CHAR(7)`, `DATE` | Mes en español, clave `YYYY-MM` y primer día del mes |
| `day_of_month`, `day_of_week`, `day_name_es` | `TINYINT`, `TINYINT`, `NVARCHAR(20)` | Día del mes y de semana ISO (`1 = Lunes .. 7 = Domingo`) |
| `is_weekend`, `is_holiday`, `holiday_name`, `holiday_type` | `BIT`, `BIT`, `NVARCHAR(150)`, `NVARCHAR(50)` | Banderas de fin de semana y feriados US/NY de Nager.Date |
| `dwh_create_date`, `dwh_update_date` | `DATETIME2` | Auditoría ETL |

### 2.2 `gold.dim_zone` (SCD Tipo 1 · TLC Zones + NYC DCP Population)
| Columna | Tipo | Descripción |
|---|---|---|
| `zone_key` | `INT` PK (`IDENTITY`) | Clave subrogada (`-1` = Desconocido) |
| `location_id` | `INT` UNIQUE | Código oficial TLC (`1`–`265`, `-1`) |
| `borough`, `zone_name`, `service_zone`, `is_known_zone` | `NVARCHAR`, `BIT` | *Borough*, nombre de zona, tipo de servicio (`Boro Zone`/`Yellow Zone`/`Airports`) |
| `borough_pop_2010`, `borough_pop_2020`, `borough_pop_2030_proj` | `BIGINT` | Población oficial NYC DCP del *borough* |
| `borough_share_2020_pct`, `borough_growth_10_20_pct` | `DECIMAL(6,2)` | Participación sobre NYC 2020 y crecimiento intercensal 2010–2020 (%) |

### 2.3 `gold.dim_weather` (SCD Tipo 1 · Open-Meteo ERA5)
| Columna | Tipo | Descripción |
|---|---|---|
| `weather_key` | `INT` PK (`IDENTITY`) | Clave subrogada (`-1` = Sin datos) |
| `weather_date` | `DATE` UNIQUE | Fecha de observación diaria (NYC Central Park/City) |
| `temp_max_c`, `temp_min_c`, `temp_avg_c` | `DECIMAL(5,2)` | Temperaturas máxima, mínima y media diaria en °C |
| `precipitation_mm`, `rain_mm`, `snowfall_cm`, `wind_max_kmh` | `DECIMAL` | Precipitación total, lluvia, nieve y viento máximo |
| `weather_condition`, `is_adverse_weather` | `NVARCHAR(30)`, `BIT` | Categoría climática y bandera `1` si precipitación >= 5 mm o nieve >= 0,5 cm |

### 2.4 `gold.dim_vendor` (**SCD Tipo 2** · Historial de Proveedores)
| Columna | Tipo | Descripción |
|---|---|---|
| `vendor_key` | `INT` PK (`IDENTITY`) | Clave subrogada por versión histórica (`-1` = Desconocido) |
| `vendor_id` | `INT` | Clave natural TLC (`1`, `2`, `5`, `6`, `-1`) |
| `vendor_name`, `vendor_brand` | `NVARCHAR` | Razón social vigente en el período (ej. `VeriFone Inc.` 2021–2023 → `Curb Mobility, LLC` 2024+) |
| `effective_from`, `effective_to`, `is_current` | `DATE`, `DATE`, `BIT` | Vigencia histórica de la versión SCD2 |

### 2.5 `gold.dim_payment_type` & `gold.dim_rate_code` (SCD Tipo 1)
* `gold.dim_payment_type`: `payment_key` (PK), `payment_type_id` (UNIQUE: `-1, 0..6`), `payment_type_name`, `payment_type_es`, `is_digital_payment`, `is_tip_eligible`.
* `gold.dim_rate_code`: `rate_code_key` (PK), `rate_code_id` (UNIQUE: `-1, 1..6, 99`), `rate_code_name`, `rate_category`.

---

## 3. Tablas Agregadas, Vistas de Minería y Salidas ML en `gold`
* `gold.agg_monthly_trips`: Serie consolidada de **60 meses** (ene. 2021 – dic. 2025) con volumen de viajes, pasajeros, ingresos, ticket promedio, distancia, duración, adopción de tarjeta, tasa de propina alta, días de clima adverso y días feriados.
* `gold.vw_series_mensual`: Vista de alimentación para `01_prophet.ipynb` y `02_arima_y_comparacion.ipynb`.
* `gold.vw_features_zonas`: Vista agregada por zona de origen (`is_known_zone = 1`) para segmentación en `03_kmeans_zonas.ipynb`.
* `gold.vw_features_viajes_propina`: Vista de viajes pagados con tarjeta (`payment_type_id = 1`) con variables de calendario, zona, clima y tarifa para `04_arbol_decision_propinas.ipynb`.
* `gold.ml_forecast_monthly` y `gold.ml_forecast_metrics`: Series pronosticadas (train/test/future + IC 95 %) y métricas comparativas (Prophet vs. ARIMA vs. Referencia).
* `gold.ml_zone_segments`: Asignación de clústeres (`k-means`) y coordenadas PCA por zona.
* `gold.ml_trip_tip_predictions`: Predicciones, probabilidades y reglas explicables del Árbol de Decisión sobre viajes con tarjeta.
