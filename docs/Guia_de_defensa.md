# Guía de defensa: Urban Pulse BI

## ¿En qué consiste el proyecto?

Urban Pulse BI es un sistema de soporte a decisiones para una operadora
hipotética de taxis verdes de Nueva York. Analiza datos de viajes de 2021
a 2025, junto con información de zonas, población, clima y feriados.

## ¿Qué decisiones busca apoyar?

1. Planificar la cantidad de vehículos, turnos e ingresos esperados.
2. Identificar zonas con características similares para orientar el despacho.
3. Estudiar los viajes con tarjeta que registran propinas altas.

## ¿Cómo se procesan los datos?

- **Bronce:** recibe los datos de las fuentes.
- **Plata:** limpia y valida los registros.
- **Oro:** organiza los datos para el análisis y el tablero.

El almacén de datos se implementa en SQL Server. Los modelos se ejecutan
en Python y sus resultados se presentan en Power BI.

## ¿Qué modelos se utilizan?

- **Prophet y ARIMA:** pronostican viajes e ingresos mensuales.
- **K-means:** agrupa zonas según su perfil operativo.
- **Árbol de decisión:** clasifica viajes con tarjeta según su propina.

## Resultados y limitaciones

La documentación reporta 3.905.829 viajes después de la limpieza y
aproximadamente USD 90,9 millones en importes registrados.

En la prueba, el árbol de propinas obtuvo 68,20 % de exactitud, frente
a 72,99 % de una referencia basada en la clase más frecuente. Por ello,
sus resultados deben interpretarse teniendo en cuenta esa limitación.