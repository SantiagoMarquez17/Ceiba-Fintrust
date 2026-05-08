# Evidencias de ejecucion

Esta carpeta contiene evidencias visuales de la ejecucion del pipeline en BigQuery y de los principales artefactos generados por la solucion.

El objetivo de estas evidencias es demostrar que el flujo fue ejecutado correctamente en GCP, que las capas `raw`, `staging` y `analytics` fueron creadas, y que la tabla final para BI quedo disponible para consumo.

## Evidencias incluidas

- `01-bigquery-datasets.png`: muestra los datasets y artefactos creados en BigQuery, incluyendo tablas raw, staging, analytics, vistas KPI y tabla final BI.
- `02-pipeline-success.png`: muestra la ejecucion exitosa del pipeline desde Python, con los pasos completados en orden.
- `03-raw-vs-staging-customers.png`: evidencia la limpieza aplicada en staging, comparando datos raw contra datos estandarizados.
- `04-dq-table-preview.png`: muestra la tabla `dq_table_relationships_detail`, usada para consolidar relaciones y reglas de calidad.
- `05-kpi-portfolio-query.png`: muestra una consulta KPI ejecutada en BigQuery para validar la cartera por cohorte.
- `06-bi-table-preview.png`: muestra la tabla final `bi_fintrust_dashboard`, preparada para ser conectada desde Power BI, Tableau o Looker.

## Relacion con el caso

Estas evidencias soportan los entregables solicitados en el enunciado:

- persistencia y transformacion de datos en BigQuery.
- ejecucion automatizada con Python.
- aplicacion de reglas de calidad.
- generacion de consultas de negocio.
- construccion de una tabla final lista para BI.

La evidencia visual complementa la documentacion tecnica incluida en:

- `docs/decisiones-tecnicas.md`
- `docs/evidencia-calidad-datos.md`
