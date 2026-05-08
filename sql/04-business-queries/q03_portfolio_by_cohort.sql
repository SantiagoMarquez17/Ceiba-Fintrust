-- Pregunta 3: cartera al dia vs cartera en mora por cohorte de originacion.
-- Grano del calculo: un registro por cuota programada.

CREATE OR REPLACE VIEW analytics_fintrust.kpi_portfolio_by_cohort AS
WITH analysis_context AS (
  -- Fecha de corte basada en el ultimo pago confirmado y valido del dataset.
  -- En un flujo productivo esta fecha podria llegar como parametro del pipeline.
  SELECT
    MAX(payment_date) AS as_of_date
  FROM analytics_fintrust.dq_table_relationships_detail
  WHERE payment_status = 'CONFIRMED'
    AND payment_quality_status = 'OK'
),
confirmed_payments_by_installment AS (
  -- Suma pagos confirmados y validos aplicados a cada cuota.
  -- Los pagos pendientes, reversados, en cero o sin match no reducen cartera.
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
  -- Se excluyen abonos/cuotas no programadas detectadas en calidad.
  SELECT DISTINCT
    loan_id,
    origination_date,
    FORMAT_DATE('%Y-%m', origination_date) AS origination_period,
    installment_id,
    due_date,
    scheduled_amount,
    installment_status
  FROM analytics_fintrust.dq_table_relationships_detail
  WHERE installment_id IS NOT NULL
    AND installment_quality_status != 'UNSCHEDULED_INSTALLMENT_OR_PAYMENT'
),
installment_portfolio AS (
  -- Calcula saldo pendiente por cuota.
  -- GREATEST evita saldos negativos cuando un pago supera el valor programado.
  SELECT
    i.loan_id,
    i.origination_period,
    i.installment_id,
    i.due_date,
    i.scheduled_amount,
    i.installment_status,
    COALESCE(p.confirmed_paid_amount, 0) AS confirmed_paid_amount,
    GREATEST(
      i.scheduled_amount - COALESCE(p.confirmed_paid_amount, 0),
      0
    ) AS outstanding_amount
  FROM installments_deduplicated AS i
  LEFT JOIN confirmed_payments_by_installment AS p
    ON i.loan_id = p.loan_id
   AND i.installment_id = p.installment_id
)
SELECT
  -- La cohorte corresponde al mes de originacion del credito.
  i.origination_period,
  a.as_of_date,
  COUNT(DISTINCT i.loan_id) AS loan_count,
  COUNT(DISTINCT i.installment_id) AS installment_count,
  SUM(CASE
    -- Cartera al dia: saldo pendiente cuya fecha de cuota aun no vence al corte.
    WHEN i.outstanding_amount > 0
     AND i.due_date >= a.as_of_date
    THEN i.outstanding_amount
    ELSE 0
  END) AS current_portfolio_amount,
  SUM(CASE
    -- Cartera en mora: saldo pendiente con fecha de cuota anterior al corte.
    WHEN i.outstanding_amount > 0
     AND i.due_date < a.as_of_date
    THEN i.outstanding_amount
    ELSE 0
  END) AS overdue_portfolio_amount,
  SUM(i.outstanding_amount) AS total_outstanding_amount,
  SAFE_DIVIDE(
    SUM(CASE
      WHEN i.outstanding_amount > 0
       AND i.due_date < a.as_of_date
      THEN i.outstanding_amount
      ELSE 0
    END),
    NULLIF(SUM(i.outstanding_amount), 0)
  ) AS overdue_portfolio_ratio
FROM installment_portfolio AS i
CROSS JOIN analysis_context AS a
GROUP BY
  i.origination_period,
  a.as_of_date;
