-- Pregunta 1: desembolso total por dia, ciudad y segmento.
-- Grano del calculo: un registro por prestamo.

CREATE OR REPLACE VIEW analytics_fintrust.kpi_daily_disbursement AS
WITH loans_deduplicated AS (
  -- Evita duplicar prestamos repetidos por cuotas o pagos en la tabla granular.
  -- El desembolso se calcula a nivel credito, no a nivel cuota ni pago.
  SELECT DISTINCT
    loan_id,
    origination_date,
    city,
    segment,
    principal_amount
  FROM analytics_fintrust.dq_table_relationships_detail
  WHERE loan_id IS NOT NULL
)
SELECT
  -- Agrupacion solicitada por negocio: dia de originacion, ciudad y segmento.
  origination_date,
  city,
  segment,
  COUNT(DISTINCT loan_id) AS grouped_daily_disbursement_loan_count,
  SUM(principal_amount) AS grouped_daily_disbursement_amount,
  AVG(principal_amount) AS grouped_daily_avg_disbursement_amount
FROM loans_deduplicated
GROUP BY
  origination_date,
  city,
  segment;
