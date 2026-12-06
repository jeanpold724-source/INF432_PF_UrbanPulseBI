# Tablero de Urban Pulse BI

El archivo INF432_PF_GXX_Informes.pbix contiene las cinco páginas y los datos importados de la capa Oro de INF432_DW_GreenTaxi en localhost\SQLEXPRESS. La copia estática de las cinco páginas es INF432_PF_GXX_Informes.pdf.

Para actualizar en otro equipo, abra el PBIX en Power BI Desktop, indique la instancia que aloja la base en la configuración del origen y use autenticación de Windows. Revise las cifras con sql/revision_actual_powerbi.sql antes de volver a exportar.

| Página | Decisión | Qué verificar |
|---|---|---|
| Resumen de flota | D1 · Capacidad y recaudación | Sin filtros, deben verse 3.905.829 viajes y USD 90.916.349,82. Compruebe que el filtro de año afecta las cifras. |
| Horario, clima y feriados | D1 · Turnos según demanda | Verifique los viajes por hora y clima. Las series de feriados y otros días son totales, por lo que conviene comparar su volumen por día antes de atribuir un efecto al feriado. |
| Cobertura territorial | D2 · Despacho por zona | Confirmar 243 zonas y cuatro perfiles tras ejecutar k-means. Contrastarlos con los flujos de origen y destino por distrito. |
| Pronóstico mensual | D1 · Selección del modelo | Comparar las tres referencias en 2025. ARIMA debe mostrar 3,35 % de error en viajes y 3,67 % en ingresos. El eje propio del pronóstico debe extenderse a 2026. |
| Propinas con tarjeta | D3 · Piloto y evaluación | Confirmar 44.030 casos de prueba, 68,20 % de exactitud y 72,99 % de referencia por clase mayoritaria. Revisar las cuatro combinaciones de la matriz de confusión. |

