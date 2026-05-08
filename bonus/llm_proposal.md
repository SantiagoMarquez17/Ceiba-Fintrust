# Propuesta LLM

Esta propuesta plantea un uso prudente de LLMs sobre la solucion analitica de FinTrust. No se propone incluir el LLM dentro del pipeline ETL, sino como una capa adicional de consumo sobre los datos ya limpios, gobernados y disponibles en BigQuery.

## Objetivo

Implementar un asistente analitico que permita a usuarios de negocio consultar indicadores financieros en lenguaje natural, generar consultas SQL controladas sobre BigQuery y obtener explicaciones simples de resultados o alertas de calidad.

Ejemplos de preguntas:

- Cual fue el recaudo confirmado por ciudad durante marzo?
- Que creditos tienen mayor saldo vencido?
- Cuanto desembolso se origino por segmento y cohorte?
- Que pagos quedaron sin cuota valida?
- Que clientes tienen creditos activos con cuotas sin pago?

## Funciones permitidas

El asistente no deberia transformar datos ni escribir en BigQuery. Su funcion seria consultar, explicar y ayudar a explorar la informacion ya procesada.
El asistente solo deberia consultar objetos aprobados:

- `analytics_fintrust.bi_fintrust_dashboard`
- `analytics_fintrust.kpi_daily_disbursement`
- `analytics_fintrust.kpi_daily_collection`
- `analytics_fintrust.kpi_portfolio_by_cohort`
- `analytics_fintrust.kpi_top_overdue_credits`

Esto reduce el riesgo de consultar tablas operativas o datos no preparados para negocio.

## Casos de uso propuestos

### 1. Consulta en lenguaje natural

El usuario escribe una pregunta de negocio. El LLM interpreta la intencion, genera un SQL de solo lectura y devuelve una tabla resumida.

Ejemplo:

Pregunta:
Cuanto recaudo confirmado hubo por ciudad en marzo de 2025?

Salida esperada:
- SQL generado sobre bi_fintrust_dashboard.
- Tabla con ciudad y monto recaudado.
- Explicacion breve del resultado.

Este caso aprovecha que `bi_fintrust_dashboard` conserva granularidad de cliente, credito, cuota y pago. Gracias a esa granularidad, el usuario puede pedir nuevos cortes sin modificar el pipeline.

### 2. Explicacion de KPIs

El asistente puede explicar indicadores ya calculados:

- desembolso diario.
- recaudo total.
- recaudo aplicado a cuotas vencidas.
- cartera vigente.
- cartera vencida.
- top creditos en atraso.

El objetivo no es reemplazar el dashboard, sino ayudar a interpretar resultados y variaciones.

### 3. Explicacion de alertas de calidad

El asistente puede traducir banderas tecnicas a lenguaje de negocio.

Ejemplos:

- `PAYMENT_WITHOUT_VALID_INSTALLMENT`: pago recibido que no coincide con una cuota programada.
- `INVALID_PAYMENT_AMOUNT`: pago confirmado con monto cero.
- `UNSCHEDULED_INSTALLMENT_OR_PAYMENT`: cuota o abono fuera del calendario esperado.
- `STATUS_SHOULD_BE_DUE`: cuota cuyo estado deberia ser revisado por patron observado.

Esto ayudaria a que usuarios no tecnicos entiendan por que un registro aparece como alerta.

## Flujo propuesto

1. Usuario hace una pregunta.
2. El asistente identifica intencion, metricas y filtros.
3. Se genera SQL usando solo tablas y columnas aprobadas.
4. Se valida que el SQL sea de solo lectura.
5. Python ejecuta la consulta en BigQuery.
6. El LLM resume el resultado en lenguaje de negocio.
7. Se guarda auditoria de pregunta y SQL.

## Beneficio esperado

La propuesta permitiria:

- reducir dependencia de analistas SQL para preguntas exploratorias.
- acelerar consultas de negocio sobre la tabla final.
- explicar alertas de calidad de forma entendible.
- descubrir nuevos KPIs sin cambiar el pipeline.
- aprovechar la granularidad del modelo final.

