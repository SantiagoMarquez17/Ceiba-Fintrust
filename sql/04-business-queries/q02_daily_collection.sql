-- Pregunta 2: recaudo diario total y recaudo aplicado a cuotas vencidas.
-- Grano del calculo: un registro por pago.

CREATE OR REPLACE VIEW analytics_fintrust.kpi_daily_collection AS
WITH payments_deduplicated AS (
  -- Evita duplicar pagos repetidos por el cruce granular cuota-pago.
  -- El recaudo se calcula a nivel pago.
  SELECT DISTINCT
    payment_id,
    payment_date,
    EXTRACT(YEAR FROM payment_date) AS payment_year,
    EXTRACT(MONTH FROM payment_date) AS payment_month,
    FORMAT_DATE('%Y-%m', payment_date) AS payment_period,
    payment_amount,
    payment_status,
    payment_quality_status,
    relationship_status,
    due_date
  FROM analytics_fintrust.dq_table_relationships_detail
  WHERE payment_id IS NOT NULL
)
SELECT
  -- Periodos auxiliares para facilitar agrupaciones en BI.
  payment_date,
  payment_year,
  payment_month,
  payment_period,
  -- Solo pagos confirmados y validos cuentan como recaudo operativo.
  COUNT(DISTINCT CASE
    WHEN payment_status = 'CONFIRMED'
     AND payment_quality_status = 'OK'
    THEN payment_id
  END) AS confirmed_payment_count,
  -- Recaudo total del dia despues de excluir pagos no confirmados o monto cero.
  SUM(CASE
    WHEN payment_status = 'CONFIRMED'
     AND payment_quality_status = 'OK'
    THEN payment_amount
    ELSE 0
  END) AS total_collection_amount,
  -- Recaudo que cubre cuotas pagadas despues de su fecha de vencimiento.
  SUM(CASE
    WHEN payment_status = 'CONFIRMED'
     AND payment_quality_status = 'OK'
     AND relationship_status = 'MATCHED_INSTALLMENT_PAYMENT'
     AND payment_date > due_date
    THEN payment_amount
    ELSE 0
  END) AS overdue_collection_amount,
  -- Pagos confirmados que entraron, pero no conciliaron contra una cuota valida.
  SUM(CASE
    WHEN payment_status = 'CONFIRMED'
     AND payment_quality_status = 'OK'
     AND relationship_status = 'PAYMENT_WITHOUT_VALID_INSTALLMENT'
    THEN payment_amount
    ELSE 0
  END) AS unmatched_collection_amount
FROM payments_deduplicated
GROUP BY
  payment_date,
  payment_year,
  payment_month,
  payment_period;
