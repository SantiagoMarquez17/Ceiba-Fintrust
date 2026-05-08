-- Pregunta 4: top 10 creditos con mayor atraso y saldo pendiente.
-- Grano del calculo: un registro por credito.

CREATE OR REPLACE VIEW analytics_fintrust.kpi_top_overdue_credits AS
WITH analysis_context AS (
  -- Fecha de corte basada en el ultimo pago confirmado y valido del dataset.
  -- Se usa la misma regla de corte que en cartera por cohorte.
  SELECT
    MAX(payment_date) AS as_of_date
  FROM analytics_fintrust.dq_table_relationships_detail
  WHERE payment_status = 'CONFIRMED'
    AND payment_quality_status = 'OK'
),
confirmed_payments_by_installment AS (
  -- Suma pagos confirmados y validos aplicados a cada cuota.
  -- Solo pagos conciliados contra cuota reducen el saldo del credito.
  SELECT
    payment_loan_id AS loan_id,
    payment_installment_id AS installment_id,
    SUM(payment_amount) AS confirmed_paid_amount
  FROM (
    SELECT DISTINCT
      payment_id,
      payment_loan_id,
      payment_installment_id,
      payment_amount
    FROM analytics_fintrust.dq_table_relationships_detail
    WHERE payment_id IS NOT NULL
      AND payment_status = 'CONFIRMED'
      AND payment_quality_status = 'OK'
      AND relationship_status = 'MATCHED_INSTALLMENT_PAYMENT'
  )
  GROUP BY
    loan_id,
    installment_id
),
installments_deduplicated AS (
  -- Deduplica cuotas programadas para no repetir saldo por multiples pagos.
  -- Mantiene dimensiones necesarias para identificar el credito en el ranking.
  SELECT DISTINCT
    customer_id,
    full_name,
    city,
    segment,
    loan_id,
    origination_date,
    FORMAT_DATE('%Y-%m', origination_date) AS origination_period,
    loan_status,
    product_type,
    installment_id,
    due_date,
    scheduled_amount
  FROM analytics_fintrust.dq_table_relationships_detail
  WHERE installment_id IS NOT NULL
    AND installment_quality_status != 'UNSCHEDULED_INSTALLMENT_OR_PAYMENT'
),
installment_portfolio AS (
  -- Calcula saldo pendiente y dias de atraso por cuota.
  -- Los dias de atraso solo aplican si queda saldo pendiente y la cuota vencio.
  SELECT
    i.customer_id,
    i.full_name,
    i.city,
    i.segment,
    i.loan_id,
    i.origination_date,
    i.origination_period,
    i.loan_status,
    i.product_type,
    i.installment_id,
    i.due_date,
    i.scheduled_amount,
    COALESCE(p.confirmed_paid_amount, 0) AS confirmed_paid_amount,
    GREATEST(
      i.scheduled_amount - COALESCE(p.confirmed_paid_amount, 0),
      0
    ) AS outstanding_amount,
    CASE
      WHEN i.scheduled_amount - COALESCE(p.confirmed_paid_amount, 0) > 0
       AND i.due_date < a.as_of_date
      THEN DATE_DIFF(a.as_of_date, i.due_date, DAY)
      ELSE 0
    END AS days_past_due,
    a.as_of_date
  FROM installments_deduplicated AS i
  CROSS JOIN analysis_context AS a
  LEFT JOIN confirmed_payments_by_installment AS p
    ON i.loan_id = p.loan_id
   AND i.installment_id = p.installment_id
),
credit_overdue_summary AS (
  -- Resume saldo pendiente y atraso maximo por credito.
  -- Este es el grano requerido para ordenar el top 10.
  SELECT
    customer_id,
    full_name,
    city,
    segment,
    loan_id,
    origination_date,
    origination_period,
    loan_status,
    product_type,
    as_of_date,
    SUM(outstanding_amount) AS pending_balance,
    SUM(CASE
      WHEN days_past_due > 0 THEN outstanding_amount
      ELSE 0
    END) AS overdue_balance,
    MAX(days_past_due) AS max_days_past_due,
    COUNT(DISTINCT CASE
      WHEN days_past_due > 0 THEN installment_id
    END) AS overdue_installment_count
  FROM installment_portfolio
  GROUP BY
    customer_id,
    full_name,
    city,
    segment,
    loan_id,
    origination_date,
    origination_period,
    loan_status,
    product_type,
    as_of_date
)
SELECT
  customer_id,
  full_name,
  city,
  segment,
  loan_id,
  origination_date,
  origination_period,
  loan_status,
  product_type,
  as_of_date,
  pending_balance,
  overdue_balance,
  max_days_past_due,
  overdue_installment_count,
  ROW_NUMBER() OVER (
    -- Prioriza mayor atraso, luego mayor saldo vencido y saldo pendiente.
    ORDER BY
      max_days_past_due DESC,
      overdue_balance DESC,
      pending_balance DESC
  ) AS credit_overdue_rank
FROM credit_overdue_summary
WHERE overdue_balance > 0
QUALIFY credit_overdue_rank <= 10;
