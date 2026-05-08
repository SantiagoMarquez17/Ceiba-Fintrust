# IDE-001 FinTrust

Solucion analitica para el caso practico de Ingeniero de Datos. El objetivo es cargar datos operativos de FinTrust en BigQuery, limpiarlos en una capa staging, construir una tabla de detalle con reglas de calidad, responder las preguntas de negocio solicitadas y dejar un dataset final listo para consumo desde Power BI, Tableau o Looker.

La solucion prioriza claridad y pragmatismo: SQL para las transformaciones de datos, Python para la orquestacion secuencial y BigQuery como motor principal.

## Alcance implementado

- Carga de las 4 tablas fuente entregadas: clientes, creditos, cuotas y pagos.
- Creacion de capas `raw_fintrust`, `staging_fintrust` y `analytics_fintrust`.
- Limpieza y estandarizacion en staging.
- Logica incremental con `MERGE` y `source_fingerprint`.
- Tabla analitica de detalle con relaciones y banderas de calidad.
- Consultas de negocio para desembolso, recaudo, cartera por cohorte y top creditos en atraso.
- Tabla final `analytics_fintrust.bi_fintrust_dashboard` lista para BI.
- Orquestacion en Python con manejo de errores de BigQuery.
- Documentacion de decisiones, supuestos y validaciones de calidad.

## Estructura del proyecto

IDE-001-fintrust/
  README.md
  .env.example
  docs/
    decisiones-tecnicas.md
    evidencia-calidad-datos.md
    evidencias/
  sql/
    00-setup/
      create_schemas.sql
    01-raw/
      create_raw_tables.sql
      load_sample_data.sql
    02-staging/
      create_staging_tables.sql
      stg_customers.sql
      stg_loans.sql
      stg_installments.sql
      stg_payments.sql
    03-analytics/
      dq_table_relationships_detail.sql
    04-business-queries/
      q01_daily_disbursement.sql
      q02_daily_collection.sql
      q03_portfolio_by_cohort.sql
      q04_top_overdue_credits.sql
    05-bi/
      bi_fintrust_dashboard.sql
  python/
    pipeline.py
    requirements.txt
  bonus/
    llm_proposal.md
  bi/
    fintrust_dashboard.pbix


## Requisitos

- Proyecto activo en GCP con BigQuery habilitado.
- Billing habilitado para poder ejecutar DML como `INSERT` y `MERGE`.
- Python 3.10 o superior.
- Credencial de servicio con permisos sobre BigQuery.

Nota sobre costos: esta prueba usa pocos datos, pero al ejecutarse en GCP real se debe tener billing activo para operaciones DML. En un ambiente productivo se recomienda configurar presupuestos, alertas de consumo y monitoreo de jobs de BigQuery.

Dependencias:

pip install -r python\requirements.txt

## Configuracion de credenciales

Crear un archivo `.env` en la raiz del proyecto tomando como base `.env.example`:

GOOGLE_APPLICATION_CREDENTIALS=C:\ruta\a\credentials\BigQuery_Admin_Key.json
GCP_PROJECT_ID=your-gcp-project-id
BQ_LOCATION=US

La llave JSON no debe subirse al repositorio. Por eso `.env`, `credentials/` y `*.json` estan incluidos en `.gitignore`.

## Ejecucion

1. Primero ubicarse en la raiz del proyecto:

cd "C:\Users\PC 1\Documents\Ceiba\IDE-001-fintrust"

2. Ejecutar el setup inicial una sola vez:

.\.venv\Scripts\python.exe python\pipeline.py --setup

Este paso crea esquemas, crea tablas raw, carga los datos de muestra y crea las tablas staging.

3. Luego ejecutar el pipeline regular:

.\.venv\Scripts\python.exe python\pipeline.py

Este paso ejecuta:

1. Staging incremental con `MERGE`.
2. Tabla DQ de relaciones y calidad.
3. Vistas de KPIs de negocio.
4. Tabla final para BI.

Nota: no se recomienda volver a ejecutar `--setup` despues de una carga exitosa, porque `load_sample_data.sql` usa `INSERT` sobre raw y podria duplicar datos. En un flujo productivo, raw seria alimentado por un proceso de ingesta controlado.

## Salidas principales en BigQuery

- `staging_fintrust.stg_customers`
- `staging_fintrust.stg_loans`
- `staging_fintrust.stg_installments`
- `staging_fintrust.stg_payments`
- `analytics_fintrust.dq_table_relationships_detail`
- `analytics_fintrust.kpi_daily_disbursement`
- `analytics_fintrust.kpi_daily_collection`
- `analytics_fintrust.kpi_portfolio_by_cohort`
- `analytics_fintrust.kpi_top_overdue_credits`
- `analytics_fintrust.bi_fintrust_dashboard`

La tabla recomendada para conectar desde Power BI es:

analytics_fintrust.bi_fintrust_dashboard

## Preguntas de negocio cubiertas

1. Desembolso total por dia, ciudad y segmento: `kpi_daily_disbursement`.
2. Recaudo diario total y recaudo aplicado a cuotas vencidas: `kpi_daily_collection`.
3. Cartera al dia vs cartera en mora por cohorte de originacion: `kpi_portfolio_by_cohort`.
4. Top 10 creditos con mayor atraso y saldo pendiente: `kpi_top_overdue_credits`.
5. Dataset listo para BI: `bi_fintrust_dashboard`.

## Tabla final para BI

`bi_fintrust_dashboard` mantiene granularidad de cliente, credito, cuota y pago. Esta decision evita limitar al usuario del dashboard a un conjunto fijo de graficos y permite construir nuevos cortes o KPIs desde Power BI.

Las columnas con prefijo `grouped_` son metricas preagrupadas que se repiten en la tabla granular para facilitar el consumo en BI. No deben sumarse libremente sobre todas las filas; deben usarse con el grano correcto o con agregaciones como `MAX`, `MIN` o `FIRST` segun el visual.

## Calidad de datos

Las principales banderas incluidas son:

- `customer_loan_status`: identifica clientes sin credito asociado.
- `relationship_status`: clasifica la relacion entre cuotas y pagos.
- `payment_quality_status`: marca pagos con monto no valido para recaudo.
- `installment_quality_status`: marca cuotas o pagos fuera del calendario esperado y estados de cuota que requieren revision.

El detalle de hallazgos y reglas esta documentado en `docs/evidencia-calidad-datos.md`.

## Uso de IA

Se uso IA como apoyo de productividad para revisar alternativas de implementacion, estructurar fragmentos reutilizables de codigo, contrastar decisiones tecnicas y apoyar la redaccion de documentacion. Las reglas de calidad y negocio se definieron a partir del analisis de los datos, las relaciones entre tablas y los criterios aplicados durante el desarrollo. El detalle esta documentado en `docs/decisiones-tecnicas.md`.

## Documentacion complementaria

- `docs/decisiones-tecnicas.md`: arquitectura, incrementalidad, manejo de errores, decisiones de BI, riesgos y uso de IA.
- `docs/evidencia-calidad-datos.md`: validaciones aplicadas, inconsistencias observadas y tratamiento de reglas de calidad.
- `docs/evidencias/`: pantallazos de ejecucion, tablas BigQuery, consultas y resultados relevantes.
- `bi/`: archivo `.pbix` y evidencias del dashboard.
