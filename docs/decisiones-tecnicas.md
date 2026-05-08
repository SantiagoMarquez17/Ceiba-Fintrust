# Decisiones tecnicas

Este documento resume las decisiones de disenio aplicadas en la solucion FinTrust. El objetivo fue construir una primera version funcional, clara y mantenible sobre GCP y BigQuery, cumpliendo el alcance de cada caso.

## Enfoque general

La solucion usa BigQuery como motor principal de almacenamiento y transformacion. Python se usa como orquestador simple para ejecutar los scripts SQL en orden, controlar errores y separar el setup inicial del flujo regular.

Se eligio un enfoque ETL:

- Los datos se cargan primero en BigQuery.
- La limpieza y transformacion se hacen con SQL.
- La capa final luego de reglas y KPIs queda lista para consumo desde Power BI, Tableau o Looker.

## Arquitectura por capas

La solucion se divide en tres esquemas o datasets:

- `raw_fintrust`: datos fuente entregados por el caso.
- `staging_fintrust`: datos limpios, estandarizados e incrementales.
- `analytics_fintrust`: relaciones, reglas de calidad, KPIs y tabla final para BI.

La estructura de SQL se separo por responsabilidad:

- `00-setup`: creacion de esquemas.
- `01-raw`: creacion y carga inicial de tablas fuente.
- `02-staging`: limpieza, deduplicacion e incrementalidad.
- `03-analytics`: tabla granular de relaciones y calidad.
- `04-business-queries`: consultas que responden preguntas del negocio.
- `05-bi`: tabla final para visualizacion.

Esta separacion permite revisar el flujo paso a paso.

## 1. Capa raw

La capa raw conserva las tablas originales:

- `customers`
- `loans`
- `installments`
- `payments`

No se corrigen datos en raw. Esta decision permite mantener trazabilidad entre la fuente entregada y las reglas aplicadas despues.

El archivo `load_sample_data.sql` se ejecuta en el setup inicial porque el caso entrega los datos como `INSERT`. En un ambiente productivo, esta capa normalmente se alimentaria desde archivos, APIs, Cloud Storage, Pub/Sub u otra fuente operacional.

## 2. Capa staging

La capa staging estandariza los datos antes de usarlos en analytics.

Reglas aplicadas:

- `TRIM` para eliminar espacios al inicio y al final.
- `UPPER` para estandarizar texto y llaves.
- `REGEXP_REPLACE` para colapsar espacios dobles.
- Remocion de acentos en nombre y ciudad de clientes.
- Deduplicacion por llave natural con `ROW_NUMBER()`.

Las llaves usadas son:

- `customer_id`
- `loan_id`
- `installment_id`
- `payment_id`

Se decidio no hacer limpiezas agresivas de negocio en staging. Staging deja los datos consistentes a nivel tecnico, pero las reglas de calidad observadas se marcan en analytics.

## 2.1. Incrementalidad

La incrementalidad se implementa con `MERGE` y `source_fingerprint`.

Cada registro limpio se convierte en una huella numerica usando:

FARM_FINGERPRINT(TO_JSON_STRING(STRUCT(...)))

La logica es:

- Si la llave no existe en staging, se inserta.
- Si la llave existe y el fingerprint cambio, se actualiza.
- Si la llave existe y el fingerprint no cambio, no se escribe de nuevo.

Este metodo evita comparar campo por campo y reduce escrituras innecesarias. Tambien es util porque la fuente no entrega un `updated_at` confiable para todas las tablas.

## 2.2. Metadata tecnica

En staging se manejan columnas de control:

- `created_at`: fecha/hora de creacion o carga del registro en staging.
- `updated_at`: fecha/hora de la ultima actualizacion por `MERGE`.
- `source_fingerprint`: huella del registro limpio.

En `payments`, el campo raw `loaded_at` se expone como `created_at` en staging porque representa el momento de carga del pago. En `customers`, se conserva el `created_at` original entregado por la fuente.

## Orquestacion con Python

El archivo `python/pipeline.py` ejecuta los scripts en orden.

Tiene dos modos:

- `--setup`: crea esquemas, tablas raw, carga datos de muestra y crea tablas staging.
- modo normal: ejecuta staging, analytics, KPIs y tabla final BI.

Se eligio una orquestacion simple porque el enunciado pide automatizar al menos una parte del proceso, pero prioriza claridad y pragmatismo. Para un caso productivo podria evolucionar a Cloud Composer, Cloud Run Jobs, Cloud Scheduler o Workflows.

## Credenciales y seguridad

Las credenciales de GCP no se dejan quemadas en el codigo. El pipeline lee la configuracion desde un archivo `.env` usando `python-dotenv`.

Variables usadas:

- `GOOGLE_APPLICATION_CREDENTIALS`: ruta local de la llave JSON de la cuenta de servicio.
- `GCP_PROJECT_ID`: proyecto de GCP donde se ejecutan los jobs de BigQuery.
- `BQ_LOCATION`: ubicacion de BigQuery, `US`.

Se incluye `.env.example` como plantilla, pero el archivo `.env`, la carpeta `credentials/` y los archivos `*.json` estan en `.gitignore`. Esto evita subir llaves o secretos al repositorio.

En un entorno productivo se recomendaria usar Secret Manager o credenciales administradas por el ambiente de ejecucion, en lugar de depender de una llave JSON local.

## Manejo de errores

El pipeline captura errores de BigQuery con `GoogleAPIError`. Esto es importante porque al trabajar en cloud pueden ocurrir errores de:

- permisos.
- billing.
- sintaxis SQL.
- ubicacion del dataset.
- cuotas.
- configuracion del proyecto.
- fallos temporales del servicio.

Cuando un SQL falla, el pipeline imprime:

- archivo que fallo.
- mensaje de BigQuery.
- `reason`.
- `location`, si BigQuery lo entrega.

Luego detiene la ejecucion con `PipelineStepError`. Esto evita que las siguientes capas se ejecuten sobre datos incompletos.

## Billing y costos

Para ejecutar comandos en BigQuery, como `INSERT` y `MERGE`, se requiere billing activo. Aunque el volumen del caso es pequenio, en un ambiente real se deben considerar:

- presupuestos de GCP.
- alertas de consumo.
- monitoreo de jobs.
- revision de bytes procesados.
- particionamiento o clustering si el volumen crece.

En esta prueba, activar el billing permite correr de forma realista la carga inicial y la logica incremental.

## 3. Capa analytics

La tabla `analytics_fintrust.dq_table_relationships_detail` consolida clientes, creditos, cuotas y pagos.

La relacion se construye asi:

1. `customers LEFT JOIN loans` para conservar clientes aunque no tengan credito.
2. `installments FULL OUTER JOIN payments` por `loan_id` e `installment_id` para conservar cuotas sin pago y pagos sin cuota valida.
3. `LEFT JOIN` entre cliente-credito y cuota-pago usando el credito como eje.

Esta decision permite analizar tanto el comportamiento normal como las inconsistencias operativas sin perder informacion.

## 3.1. Banderas de calidad

Se usaron banderas textuales porque son faciles de entender y consumir en BI:

- `customer_loan_status`
- `relationship_status`
- `payment_quality_status`
- `installment_quality_status`

No se crearon muchas columnas booleanas porque eso haria el modelo mas dificil de explicar y mantener. Una columna por dominio permite filtrar, contar y visualizar los estados de calidad.

## 4. Consultas de negocio

Las preguntas del caso se implementaron en vistas:

- `kpi_daily_disbursement`
- `kpi_daily_collection`
- `kpi_portfolio_by_cohort`
- `kpi_top_overdue_credits`

Estas vistas dejan la logica de negocio separada y auditable. La tabla final de BI las incorpora para facilitar el consumo del dashboard.

## 5. Tabla final para BI

La tabla `analytics_fintrust.bi_fintrust_dashboard` se dejo granular a nivel cliente, credito, cuota y pago.

La razon es no limitar al duenio del dashboard a un conjunto fijo de indicadores. Con una tabla granular, Power BI puede construir nuevos cortes por ciudad, segmento, cohorte, estado de calidad, credito, pago o cuota.

Las columnas con prefijo `grouped_` son metricas preagrupadas incorporadas para facilitar visuales y tarjetas. Como se repiten en una tabla granular, deben usarse con cuidado:

- no deben sumarse libremente sobre todas las filas.
- deben usarse con el grano correcto.
- en Power BI pueden usarse con `MAX`, `MIN` o `FIRST` segun el visual.

## Reglas financieras aplicadas

Para cartera se definio una fecha de corte (`as_of_date`) basada en el ultimo pago confirmado y valido del dataset.

Con esa fecha:

- cartera al dia: saldo pendiente cuya `due_date` es mayor o igual a la fecha de corte.
- cartera en mora: saldo pendiente cuya `due_date` es menor a la fecha de corte.
- saldo pendiente: `scheduled_amount - confirmed_paid_amount`, acotado a minimo cero.

Solo reducen cartera los pagos:

- `payment_status = 'CONFIRMED'`
- `payment_quality_status = 'OK'`
- `relationship_status = 'MATCHED_INSTALLMENT_PAYMENT'`

Pagos pendientes, reversados, en cero o sin cuota valida se conservan, pero no reducen saldo.

## Uso de IA

Se uso IA como apoyo de productividad, no como reemplazo del analisis. El apoyo se concentro en:

- revisar alternativas de implementacion en BigQuery.
- acelerar escritura de codigo repetible.
- contrastar decisiones de modelado.
- apoyar la redaccion tecnica.

Las reglas finales salieron del analisis de los datos, las relaciones observadas y los criterios definidos durante el desarrollo. La IA ayudo a contrastar y ordenar ideas, pero las decisiones de negocio y calidad fueron aplicadas con criterio propio.

## Riesgos conocidos

- `load_sample_data.sql` debe ejecutarse una sola vez para evitar duplicados en raw.
- Algunas reglas de calidad fueron inferidas por patron de datos y deberian validarse con negocio antes de corregir registros en produccion.
- La fuente no entrega `updated_at` confiable para todas las tablas; por eso se usa fingerprint.
- Las columnas `grouped_` requieren buen uso en BI para evitar doble conteo.
- No se implemento scheduler productivo, aunque el pipeline queda listo para integrarse con uno.
