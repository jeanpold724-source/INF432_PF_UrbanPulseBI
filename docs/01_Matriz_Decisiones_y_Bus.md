# Requerimientos · Matriz de Decisiones y Matriz de Bus

## 1. Matriz de Decisiones (R1)

> Cada algoritmo de minería y cada página del informe en Power BI apunta explícitamente a una fila (`D1`, `D2`, `D3`) de esta matriz.

| N.º | Decisión de negocio | Decisor | Frecuencia | KPI (fórmula explícita) | Pregunta analítica | Datos de Capa Oro (`gold`) | Técnica de apoyo |
|---|---|---|---|---|---|---|---|
| **D1** | Dimensionar la capacidad mensual de flota, turnos de conductores y presupuesto operativo / metas de recaudación | Gerente de Operaciones y Finanzas | Mensual | $\text{Error de Pronóstico (MAPE)} = \frac{100}{n}\sum_{t=1}^{n}\left|\frac{Y_t - \hat{Y}_t}{Y_t}\right|$ <br> $\text{Cobertura IC 95\%} = \frac{\text{Meses reales dentro de } [\hat{Y}_{inf}, \hat{Y}_{sup}]}{n}$ | ¿Cuánto será el volumen de viajes y la recaudación total mensual en los próximos 12 meses, y cómo influyen la estacionalidad anual y los feriados? | `gold.fact_trips`, `gold.dim_date`, `gold.agg_monthly_trips` | **SQL OLAP (`ROLLUP`, `LAG`)** + **Prophet** y **ARIMA** (comparados vs. referencia) |
| **D2** | Rebalancear la cobertura territorial de unidades y priorizar zonas según perfil operativo y densidad poblacional | Jefe de Despacho y Cobertura Territorial | Trimestral | $\text{Ingreso por Milla Útil} = \frac{\sum \text{total\_amount}}{\sum \text{trip\_distance}}$ <br> $\text{Penetración por 1000 hab.} = \frac{\text{Viajes origen} \times 1000}{\text{Población Borough 2020}}$ | ¿Qué grupos naturales de zonas existen en NYC según volumen, distancia, ticket promedio, estacionalidad climática y uso nocturno/fin de semana? | `gold.fact_trips`, `gold.dim_zone` (con población DCP), `gold.dim_weather`, `gold.vw_features_zonas` | **SQL (`RANK`, `CUBE`)** + **k-means** (con `StandardScaler`, Codo y Silueta) |
| **D3** | Diseñar incentivos de cobro digital y asignar turnos en contextos de mayor propina electrónica y rentabilidad por viaje | Gerente Comercial y Calidad de Servicio | Semanal | $\text{Tasa de Propina Alta} = \frac{\text{Viajes tarjeta con } \frac{\text{tip\_amount}}{\text{fare\_amount}} \ge 0.15}{\text{Total viajes pagados con tarjeta}} \times 100$ | ¿Qué reglas explicables (zona, franja horaria, clima, distancia, tipo de tarifa) determinan que un viaje pagado con tarjeta obtenga una propina alta ($\ge 15\%$)? | `gold.fact_trips`, `gold.dim_date`, `gold.dim_zone`, `gold.dim_weather`, `gold.dim_rate_code`, `gold.vw_features_viajes_propina` | **SQL analítico** + **Árbol de decisión** (`GridSearchCV`, matriz de confusión y reglas de negocio) |

---

## 2. Matriz de Bus (Procesos de negocio × Dimensiones conformadas)

| Proceso de negocio (Tabla de hechos / agregado) | `dim_date` | `dim_zone` *(Origen / Destino)* | `dim_weather` | `dim_vendor` *(SCD2)* | `dim_payment_type` | `dim_rate_code` |
|---|:---:|:---:|:---:|:---:|:---:|:---:|
| **Viajes y facturación de taxis verdes** (`gold.fact_trips` · grano: 1 viaje completado/registrado) | **X** | **X** *(role-playing PU / DO)* | **X** | **X** | **X** | **X** |
| **Resumen mensual de demanda e ingresos** (`gold.agg_monthly_trips` · grano: 1 mes calendario) | **X** *(nivel mes)* | — | **X** *(agregado mensual)* | — | — | — |
| **Desempeño territorial por zona** (`gold.ml_zone_segments` · grano: 1 zona origen) | — | **X** | — | — | — | — |
| **Evaluación de propinas en viajes con tarjeta** (`gold.ml_trip_tip_predictions` · grano: 1 viaje evaluado) | **X** | **X** | **X** | **X** | **X** | **X** |
