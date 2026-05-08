# Evidencia de calidad de datos

Este documento resume las validaciones aplicadas y las inconsistencias observadas durante el analisis del caso FinTrust.

El enfoque fue marcar los casos atipicos y conservarlos en la capa analitica. No se corrigieron valores en raw ni se reasignaron pagos manualmente, porque varias reglas fueron inferidas del comportamiento de los datos y no estaban definidas formalmente en el enunciado.

## Validaciones en staging

En staging se aplicaron validaciones tecnicas para dejar una base consistente:

- llaves en mayuscula con `UPPER(TRIM(...))`.
- textos en mayuscula.
- espacios dobles convertidos a un solo espacio.
- remocion de acentos en nombres y ciudades.
- deduplicacion por llave natural.
- control incremental con `source_fingerprint`.

Estas validaciones evitan diferencias artificiales por formato y reducen reprocesamiento innecesario.

## Validaciones de relacion

La tabla `analytics_fintrust.dq_table_relationships_detail` permite revisar la relacion entre clientes, creditos, cuotas y pagos.

Banderas principales:

- `customer_loan_status`: estado de relacion cliente-credito.
- `relationship_status`: estado de relacion cuota-pago.
- `payment_quality_status`: calidad del pago.
- `installment_quality_status`: calidad o revision requerida de la cuota.

## Cliente sin credito

Se conserva el cliente aunque no tenga credito asociado.

Esto no necesariamente es un error. Puede representar clientes registrados que aun no han originado credito. Se marca para que negocio pueda revisar cobertura entre clientes y creditos.

Tratamiento:

customer_loan_status = 'CUSTOMER_WITHOUT_LOAN'

## Cuotas sin pago

Las cuotas sin pago no son automaticamente errores. Pueden representar cartera pendiente, cuotas futuras o cuotas vencidas sin recaudo.

Tratamiento:

relationship_status = 'INSTALLMENT_WITHOUT_PAYMENT'

Estas cuotas son importantes para calcular cartera al dia y cartera en mora.

## Pagos sin cuota valida

Se observaron pagos que no coinciden con una combinacion existente de `loan_id` e `installment_id` en cuotas.

Estos casos pueden representar:

- abonos no programados.
- pagos mal referenciados.
- ajustes operativos.
- pagos pendientes.
- reversos.
- registros que requieren conciliacion manual.

No se reasignaron automaticamente a otra cuota porque no existe una regla formal que indique a cual cuota deben aplicarse, solo se asignaron al credito.

Tratamiento:

relationship_status = 'PAYMENT_WITHOUT_VALID_INSTALLMENT'

Estos pagos se conservan para auditoria y se pueden mostrar como recaudo no conciliado.

## Pago confirmado con monto cero

Se observo un pago con `payment_status = 'CONFIRMED'` y `payment_amount = 0`.

Aunque el estado sea confirmado, el monto no aporta al recaudo y puede distorsionar indicadores si no se filtra.

Tratamiento:

payment_quality_status = 'INVALID_PAYMENT_AMOUNT'

El registro se conserva, pero no cuenta como recaudo valido ni reduce cartera.

## Cuota 99 / abono no programado

Se observo un caso con:

- `installment_number = 99`
- fecha de cuota igual a la fecha de originacion del credito.
- pago posterior por un valor menor al valor regular esperado de cuota.

Inicialmente podia parecer una cuota mal numerada. Sin embargo, por el valor y la relacion con el pago, el caso se trato como posible abono o registro no programado.

No se corrigio el numero de cuota ni la fecha porque seria modificar la fuente con una regla inferida.

Tratamiento:

installment_quality_status = 'UNSCHEDULED_INSTALLMENT_OR_PAYMENT'

Esta marca permite excluir el caso de cartera programada, pero mantenerlo visible para analisis y conciliacion.

## Cuota final marcada como LATE

Se observo una cuota final sin pago marcada como `LATE`.

Por el patron de los datos, las cuotas sin pago intermedias pueden aparecer como `LATE`, mientras que la ultima cuota pendiente suele aparecer como `DUE`.

Como esta regla fue inferida y no definida por negocio, no se modifica el estado original. Solo se marca para revision.

Tratamiento:

installment_quality_status = 'STATUS_SHOULD_BE_DUE'

Esta cuota sigue participando en cartera porque es una cuota programada. La bandera solo indica que el estado debe revisarse.

## Pagos pendientes y reversados

Los pagos con estado `PENDING` o `REVERSED` se conservan en la tabla analitica, pero no se usan para reducir cartera ni para recaudo confirmado.

Regla:

payment_status = 'CONFIRMED'
AND payment_quality_status = 'OK'

Solo esos pagos se consideran recaudo valido.

## Reglas usadas en KPIs

### a. Desembolso diario

El desembolso se calcula a nivel credito. Por eso se deduplican creditos antes de sumar `principal_amount`.

Grano:

origination_date + city + segment

### b. Recaudo diario

El recaudo se calcula a nivel pago.

Recaudo valido:

payment_status = 'CONFIRMED'
AND payment_quality_status = 'OK'

Recaudo aplicado a cuotas vencidas:

relationship_status = 'MATCHED_INSTALLMENT_PAYMENT'
AND payment_date > due_date

Pagos confirmados sin cuota valida se separan como recaudo no conciliado.

### c. Cartera por cohorte

Para cartera se usan cuotas programadas. Se excluyen los casos marcados como:

installment_quality_status = 'UNSCHEDULED_INSTALLMENT_OR_PAYMENT'

El saldo pendiente se calcula como:

scheduled_amount - confirmed_paid_amount

El resultado se acota a minimo cero para evitar saldos negativos cuando el pago supera el valor programado.

La fecha de corte (`as_of_date`) se toma como la ultima fecha de pago confirmado y valido del dataset.

### d. Top 10 creditos con atraso

El top se calcula sobre creditos con saldo vencido mayor a cero.

Criterio de orden:

1. mayor cantidad de dias de atraso.
2. mayor saldo vencido.
3. mayor saldo pendiente.

## Consultas de validacion sugeridas

Conteo por relacion cuota-pago:

```sql
SELECT
  relationship_status,
  COUNT(*) AS total
FROM `ceiba-caso-practico.analytics_fintrust.dq_table_relationships_detail`
GROUP BY relationship_status
ORDER BY total DESC;
```

Calidad de pagos:

```sql
SELECT
  payment_quality_status,
  COUNT(*) AS total
FROM `ceiba-caso-practico.analytics_fintrust.dq_table_relationships_detail`
GROUP BY payment_quality_status
ORDER BY total DESC;
```

Calidad de cuotas:

```sql
SELECT
  installment_quality_status,
  COUNT(*) AS total
FROM `ceiba-caso-practico.analytics_fintrust.dq_table_relationships_detail`
GROUP BY installment_quality_status
ORDER BY total DESC;
```

Pagos sin cuota valida:

```sql
SELECT
  payment_id,
  payment_loan_id,
  payment_installment_id,
  payment_date,
  payment_amount,
  payment_channel,
  payment_status
FROM `ceiba-caso-practico.analytics_fintrust.dq_table_relationships_detail`
WHERE relationship_status = 'PAYMENT_WITHOUT_VALID_INSTALLMENT'
ORDER BY payment_id;
```

Pago confirmado con monto cero:

```sql
SELECT
  payment_id,
  payment_loan_id,
  payment_installment_id,
  payment_amount,
  payment_status
FROM `ceiba-caso-practico.analytics_fintrust.dq_table_relationships_detail`
WHERE payment_quality_status = 'INVALID_PAYMENT_AMOUNT';
```

Cuotas o pagos no programados:

```sql
SELECT
  loan_id,
  installment_id,
  installment_number,
  due_date,
  scheduled_amount,
  payment_id,
  payment_date,
  payment_amount,
  installment_quality_status
FROM `ceiba-caso-practico.analytics_fintrust.dq_table_relationships_detail`
WHERE installment_quality_status = 'UNSCHEDULED_INSTALLMENT_OR_PAYMENT';
```

## Impacto en dashboard

Las banderas de calidad se conservan en `bi_fintrust_dashboard` para que el dashboard pueda mostrar:

- clientes sin credito.
- cuotas sin pago.
- pagos sin cuota valida.
- pagos con monto cero.
- cuotas o abonos no programados.
- estados de cuota que requieren revision.

Esto permite que el tablero no solo muestre KPIs financieros, sino tambien alertas operativas de calidad de datos.

## Evidencias visuales

Las evidencias visuales guardadas estan en:

docs/evidencias/

Archivos incluidos:

- `01-bigquery-datasets.png`: muestra los datasets y artefactos creados en BigQuery.
- `02-pipeline-success.png`: muestra la ejecucion exitosa del pipeline desde Python.
- `03-raw-vs-staging-customers.png`: evidencia la limpieza aplicada en staging comparando raw contra staging.
- `04-dq-table-preview.png`: muestra la tabla `dq_table_relationships_detail`, donde se consolidan relaciones y banderas de calidad.
- `05-kpi-portfolio-query.png`: muestra una consulta KPI ejecutada para validar cartera por cohorte.
- `06-bi-table-preview.png`: muestra la tabla final `bi_fintrust_dashboard` lista para consumo BI.

Los conteos y consultas de validacion de calidad se documentan en la seccion anterior como SQL reproducible. No se incluyen como pantallazos separados en esta version de evidencias.

No se deben adjuntar llaves JSON ni archivos de credenciales.
