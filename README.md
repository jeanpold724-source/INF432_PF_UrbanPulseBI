# INF432 · Urban Pulse BI · Sistema de Soporte a la Decisión

El equipo se identifica como **Urban Pulse BI**. El repositorio utiliza `INF432_PF_UrbanPulseBI` y conserva los nombres internos `INF432_PF_GXX_*` hasta que el docente asigne un número de grupo oficial (`INF432_PF_G##`, conforme a la sección 6.1 del enunciado).

## 1. Información general
* **Asignatura:** INF432 · Sistemas para el Soporte a la Toma de Decisiones (UAGRM – FICCT)
* **Integrantes:** Jhamil Serrudo (213121662). Jean Pold Magno Cayo (222008938). Aporte al proyecto: 50 % por integrante.
* **Rubro y escenario:** Transporte Urbano y Movilidad Regulada — **Operadora de Flota y Despacho de Taxis Verdes (*Green Taxis / Boro Taxis*) en Nueva York (2021–2025)**.
* **Objetivo del DSS:** Integrar los registros reales de viajes, catálogos geográficos/demográficos, clima diario y feriados en un Data Warehouse por capas (Bronce, Plata, Oro + Control ETL) en SQL Server, aplicar **Prophet**, **ARIMA**, **k-means** y **Árbol de decisión** leyendo y escribiendo en la capa Oro, y exponer un tablero ejecutivo de 5 páginas en Power BI para la toma de decisiones operativas y comerciales.

---

## 2. Fuentes de datos integradas (5 conjuntos integrados en 3 formatos)

| # | Fuente | Organismo / Origen | Formato | Volumen y período | Licencia |
|---|---|---|---|---|---|
| 1 | **Green Taxi Trip Records (LPEP)** (`green_tripdata_2021-01.parquet` a `2025-12.parquet`) | NYC Taxi and Limousine Commission (TLC) | Parquet (60 archivos, 82,58 MB total; 1,12–2,17 MB c/u) | **3 947 810** filas crudas · **60 meses** (ene. 2021 – dic. 2025) | NYC Open Data Terms of Use |
| 2 | **Taxi Zone Lookup** (`taxi_zone_lookup.csv`) | NYC Taxi and Limousine Commission (TLC) | CSV | **265** zonas oficiales (`LocationID`, `Borough`, `Zone`, `service_zone`) | NYC Open Data Terms of Use |
| 3 | **New York City Population by Borough, 1950–2040** (`nyc_population_borough.json`, ID `xywu-7bv9`) | NYC Department of City Planning (DCP) | JSON (Socrata API) | **6** filas (NYC Total + 5 *boroughs*, censos 2010–2020 y proyección 2030) | NYC Open Data Terms of Use |
| 4 | **NYC Historical Daily Weather** (`nyc_weather_2021_2025.json`) | Open-Meteo Historical Weather API (ERA5/NOAA) | JSON | **1 826** días continuos (2021-01-01 a 2025-12-31, 0 nulos) | CC BY 4.0 |
| 5 | **US / New York Public Holidays** (`us_holidays_2021_2025.json`) | Nager.Date Public Holidays API | JSON | **85** registros totales (**60** fechas distintas aplicables a `US-NY`, 2021–2025) | MIT / Open Data |

### Referencias (APA 7)
* New York City Department of City Planning. (2023). *New York City Population by Borough, 1950 - 2040* (`xywu-7bv9`) [Conjunto de datos]. NYC Open Data. https://data.cityofnewyork.us/d/xywu-7bv9
* New York City Taxi and Limousine Commission. (2026). *TLC Trip Record Data: Green Taxi (LPEP) & Taxi Zone Lookup* (enero 2021 – diciembre 2025) [Conjunto de datos]. City of New York. https://www.nyc.gov/site/tlc/about/tlc-trip-record-data.page
* Open-Meteo. (2026). *Historical Weather API (ERA5 Reanalysis, New York City 2021–2025)* [Conjunto de datos]. Open-Meteo. https://open-meteo.com/ (Licencia CC BY 4.0)
* Nager.Date. (2026). *Public Holidays API — United States (2021–2025)* [Conjunto de datos]. https://date.nager.at/

---

## 3. Arquitectura y estructura del repositorio

```text
INF432_PF_UrbanPulseBI/
├── README.md
├── .gitignore
├── .gitattributes
├── ejecutar_proyecto.ps1           # Orquestador: -Modo Inicial | Actualizar | Mineria | Validar
├── data/
│   └── raw/
│       ├── trips/                  # 60 Parquet oficiales (2021-01 a 2025-12)
│       ├── catalogs/               # taxi_zone_lookup.csv + nyc_population_borough.json
│       ├── weather/                # nyc_weather_2021_2025.json
│       └── holidays/               # us_holidays_2021_2025.json
├── sql/
│   ├── 00_base_y_esquemas/         # BD INF432_DW_GreenTaxi, esquemas bronze/silver/gold/etl y control
│   ├── 01_bronze/                  # Exportador 1:1 a CSV staging + DDL + SP bronze.load_bronze
│   ├── 02_silver/                  # DDL + SP silver.load_silver + rechazos + quality_checks_silver.sql
│   ├── 03_gold/                    # Modelo estrella físico + SCD + SP gold.load_gold + vistas minería
│   ├── 04_consultas/               # 7 consultas analíticas (ROLLUP/CUBE, LAG, RANK, DENSE_RANK, etc.)
│   ├── ejecutar_todo.sql           # Instalación en una base nueva
│   ├── cargar_capas.sql            # Carga secuencial Bronce -> Plata -> Oro
│   ├── actualizar_corte.sql        # Recarga del corte 2021–2025
│   ├── revision_actual_powerbi.sql # Consultas de contraste contra tablero Power BI
│   └── validar_resultados.sql      # Contraste de tablas y métricas
├── mineria/
│   ├── requirements.txt
│   ├── 01_prophet.ipynb
│   ├── 02_arima_y_comparacion.ipynb
│   ├── 03_kmeans_zonas.ipynb
│   └── 04_arbol_decision_propinas.ipynb
├── powerbi/
│   ├── 01_Modelo_y_Medidas_DAX.md
│   ├── 02_Guia_5_Paginas_PowerBI.md
│   ├── 03_Script_Conexion_M_Gold.pq
│   ├── INF432_PF_GXX_Informes.pbix  # Excluido en .gitignore (>100 MB); usar enlace en sección 5
│   └── INF432_PF_GXX_Informes.pdf   # Exportación de las cinco páginas
└── docs/
    ├── AnexoA_Ficha_Proyecto.md
    ├── 01_Matriz_Decisiones_y_Bus.md
    ├── 02_Perfilado_Fuentes_Raw.md
    ├── 03_Diccionario_Datos_Oro.md
    ├── INF432_PF_GXX_Informe.docx / .pdf
    ├── INF432_PF_GXX_Bitacora_ETL.docx / .pdf
    ├── INF432_PF_GXX_Diapositivas.pptx / .pdf
    └── figuras/                        # 17 figuras PNG (arquitectura, OLAP, ML y 5 páginas Power BI)
```

---


## 4. Ejecutar el proyecto en Windows

Use SQL Server 2022 Express o Developer, `sqlcmd`, el controlador Microsoft ODBC 18 o 17 para SQL Server, Python 3.13 y Power BI Desktop. Ejecute desde la raíz del proyecto. La cuenta del servicio de SQL Server debe tener permiso de lectura sobre los CSV de este directorio. Si el servidor se ejecuta en otro equipo, copie el repositorio al equipo servidor para que BULK INSERT pueda leer los archivos.

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r mineria\requirements.txt
powershell -ExecutionPolicy Bypass -File .\ejecutar_proyecto.ps1 -Modo Inicial -Python .\.venv\Scripts\python.exe
powershell -ExecutionPolicy Bypass -File .\ejecutar_proyecto.ps1 -Modo Actualizar -Python .\.venv\Scripts\python.exe
powershell -ExecutionPolicy Bypass -File .\ejecutar_proyecto.ps1 -Modo Mineria -Python .\.venv\Scripts\python.exe
powershell -ExecutionPolicy Bypass -File .\ejecutar_proyecto.ps1 -Modo Validar
```

> Si su intérprete global `python` ya tiene instaladas las dependencias de `mineria\requirements.txt`, puede omitir el parámetro `-Python` (el script usa `python` por defecto).

1. **Inicial** solo instala en una base nueva. Si `INF432_DW_GreenTaxi` ya existe, el script se detiene. Para reproducir desde cero con una base ya ocupada, use una instancia de pruebas separada.
2. **Actualizar** repite la carga del corte histórico. No borra la base. Como la recarga de Oro regenera claves de viaje, elimina las salidas anteriores de los modelos y requiere ejecutar **Mineria** a continuación. El corte está fijado a 2021–2025. Ampliar el período requiere revisar los filtros, el calendario, los feriados y la división temporal de los modelos.
3. **Mineria** ejecuta y guarda, en orden, Prophet, ARIMA, k-means y árbol. **Validar** contrasta los conteos y presenta los errores de pronóstico, los segmentos y la exactitud de prueba. En la primera carga y en la recarga se debe observar el mismo número de viajes si las fuentes son idénticas.
4. Use `-Servidor "EQUIPO\INSTANCIA"` en todos los modos si la instancia no es `.\SQLEXPRESS`. Configure ese mismo servidor en el origen de datos de Power BI.
5. Abra el PBIX en Power BI Desktop. Ya contiene los datos importados del corte revisado. Si va a actualizarlo, configure la instancia que contiene la capa Oro y use autenticación de Windows. Consulte [la guía de Power BI](powerbi/02_Guia_5_Paginas_PowerBI.md).

## 5. Material de entrega

- [Informe técnico](docs/INF432_PF_GXX_Informe.pdf), [bitácora ETL](docs/INF432_PF_GXX_Bitacora_ETL.pdf), [diapositivas](docs/INF432_PF_GXX_Diapositivas.pdf) y [tablero de cinco páginas](powerbi/INF432_PF_GXX_Informes.pdf). Los archivos editables acompañan cada PDF, junto con las consultas de auditoría en [sql/validar_resultados.sql](sql/validar_resultados.sql) y [sql/revision_actual_powerbi.sql](sql/revision_actual_powerbi.sql).
- El archivo editable `powerbi/INF432_PF_GXX_Informes.pbix` (~178 MiB) supera el límite de 100 MB de GitHub, por lo que está excluido en `.gitignore` y disponible únicamente en el paquete local o mediante enlace externo: `[Pendiente: agregar enlace de descarga de INF432_PF_GXX_Informes.pbix]`.
- El ZIP incluye los 60 Parquet originales y los catálogos. El lote de viajes supera los 50 MB. Para el repositorio, se puede publicar un enlace al lote completo o dirigir al portal de TLC ya citado y especificar los 60 meses de Green Taxi. Los CSV de staging se generan con el script de carga.

## 6. Publicación

El enunciado pide publicar en GitHub, conservar aportes de ambos integrantes con sus cuentas y marcar la versión revisada con la etiqueta `entrega-final`. En el aula se entrega el enlace del repositorio. Si es privado, el docente debe tener acceso. Agreguen aquí el enlace de descarga del PBIX y el enlace del repositorio una vez disponibles.
