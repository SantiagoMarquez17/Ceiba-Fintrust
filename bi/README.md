# Dashboard BI

Esta carpeta contiene el tablero construido en Power BI para consumir la tabla final:

analytics_fintrust.bi_fintrust_dashboard

## Archivos incluidos

- `Fintrust_Bi.pbix`: archivo Power BI con el dashboard final.
- `KPIs Financieros.png`: pantallazo de la pagina financiera del dashboard.
- `Calidad de Datos.png`: pantallazo de la pagina de revision de calidad de datos.

## Pagina 1: KPIs Financieros

Esta pagina resume los indicadores financieros solicitados en el caso:

- desembolso total.
- recaudo confirmado.
- cartera total.
- cartera en mora.
- porcentaje de cartera en mora.

Tambien incluye visuales para responder las preguntas principales del enunciado:

- recaudo diario total vs recaudo aplicado a cuotas en mora.
- desembolso por dia, ciudad y segmento.
- cartera al dia vs cartera en mora por cohorte.
- top 10 creditos con mayor retraso.

Los campos preagrupados con prefijo `grouped_` se usan para consumir los KPIs calculados previamente en SQL y evitar recrear toda la logica en Power BI.

## Pagina 2: Calidad de Datos

Esta pagina muestra los casos marcados por las reglas de calidad implementadas en BigQuery.

Incluye tablas de revision para:

- pagos con monto invalido.
- cuotas a revisar.
- pagos sin cuota valida.
- cuotas sin pago.

El objetivo de esta pagina no es solo contar errores, sino permitir que el usuario identifique directamente el credito, cuota o pago relacionado con cada bandera de calidad.

## Consideraciones

- La tabla final se dejo granular para permitir nuevos cortes y analisis desde Power BI.
- Las columnas `grouped_` corresponden a metricas calculadas en SQL y deben usarse con el grano correcto para evitar doble conteo.
- El dashboard complementa la documentacion de calidad incluida en `docs/evidencia-calidad-datos.md`.
