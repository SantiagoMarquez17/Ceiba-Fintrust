-- Tabla de detalle para revisar relaciones y calidad entre entidades.
-- Granoularidad: una fila por combinacion cliente-prestamo-cuota-pago disponible.
-- Conserva duplicados naturales del detalle para auditoria y reglas futuras.

CREATE OR REPLACE TABLE analytics_fintrust.dq_table_relationships_detail AS
WITH customer_loan AS (
  -- Conserva todos los clientes y relaciona sus prestamos cuando existen.
  SELECT
    c.customer_id,
    c.full_name,
    c.city,
    c.segment,
    c.monthly_income,
    l.loan_id,
    l.origination_date,
    l.principal_amount,
    l.annual_rate,
    l.term_months,
    l.loan_status,
    l.product_type
  FROM staging_fintrust.stg_customers AS c
  LEFT JOIN staging_fintrust.stg_loans AS l
    ON c.customer_id = l.customer_id
),
installment_payment AS (
  -- Conserva cuotas y pagos aunque no exista coincidencia entre ambos.
  SELECT
    i.loan_id AS installment_loan_id,
    i.installment_id,
    i.installment_number,
    i.due_date,
    i.principal_due,
    i.interest_due,
    i.principal_due + i.interest_due AS scheduled_amount,
    i.installment_status,
    p.loan_id AS payment_loan_id,
    p.installment_id AS payment_installment_id,
    p.payment_id,
    p.payment_date,
    p.payment_amount,
    p.payment_channel,
    p.payment_status,
    -- Marca pagos con monto no util para recaudo.
    CASE
      WHEN p.payment_id IS NULL THEN NULL
      WHEN p.payment_amount <= 0 THEN 'INVALID_PAYMENT_AMOUNT'
      ELSE 'OK'
    END AS payment_quality_status,
    -- Clasifica la relacion tecnica entre cuota y pago.
    CASE
      WHEN i.installment_id IS NOT NULL AND p.payment_id IS NOT NULL
        THEN 'MATCHED_INSTALLMENT_PAYMENT'
      WHEN i.installment_id IS NOT NULL AND p.payment_id IS NULL
        THEN 'INSTALLMENT_WITHOUT_PAYMENT'
      WHEN i.installment_id IS NULL AND p.payment_id IS NOT NULL
        THEN 'PAYMENT_WITHOUT_VALID_INSTALLMENT'
      ELSE 'UNCLASSIFIED'
    END AS relationship_status
  FROM staging_fintrust.stg_installments AS i
  FULL OUTER JOIN staging_fintrust.stg_payments AS p
    ON i.loan_id = p.loan_id
   AND i.installment_id = p.installment_id
),
relationship_base AS (
  -- Une la relacion cliente-prestamo con el detalle cuota-pago.
  SELECT
    cl.customer_id,
    cl.full_name,
    cl.city,
    cl.segment,
    cl.monthly_income,
    cl.loan_id,
    cl.origination_date,
    cl.principal_amount,
    cl.annual_rate,
    cl.term_months,
    cl.loan_status,
    cl.product_type,
    ip.installment_loan_id,
    ip.installment_id,
    ip.installment_number,
    ip.due_date,
    ip.principal_due,
    ip.interest_due,
    ip.scheduled_amount,
    ip.installment_status,
    -- Identifica cuotas o abonos fuera del calendario esperado del credito.
    CASE
      WHEN ip.installment_id IS NULL THEN NULL
      WHEN ip.installment_number > cl.term_months
        OR ip.due_date <= cl.origination_date
        THEN 'UNSCHEDULED_INSTALLMENT_OR_PAYMENT'
      ELSE 'OK'
    END AS installment_quality_status,
    ip.payment_loan_id,
    ip.payment_installment_id,
    ip.payment_id,
    ip.payment_date,
    ip.payment_amount,
    ip.payment_channel,
    ip.payment_status,
    ip.payment_quality_status,
    ip.relationship_status
  FROM customer_loan AS cl
  LEFT JOIN installment_payment AS ip
    ON cl.loan_id = COALESCE(ip.installment_loan_id, ip.payment_loan_id)
),
relationship_enriched AS (
  -- Calcula referencias por prestamo para reglas de calidad posteriores.
  SELECT
    *,
    MAX(
      CASE
        WHEN installment_quality_status = 'OK'
         AND payment_id IS NULL
        THEN installment_number
      END
    ) OVER (PARTITION BY loan_id) AS last_unpaid_scheduled_installment_number
  FROM relationship_base
)
-- Expone el detalle final con marcas de calidad y relacion.
SELECT
  customer_id,
  full_name,
  city,
  segment,
  monthly_income,
  loan_id,
  origination_date,
  principal_amount,
  annual_rate,
  term_months,
  loan_status,
  product_type,
  -- Identifica clientes que aun no tienen prestamos asociados.
  CASE
    WHEN customer_id IS NULL THEN NULL
    WHEN loan_id IS NULL THEN 'CUSTOMER_WITHOUT_LOAN'
    ELSE 'OK'
  END AS customer_loan_status,
  installment_loan_id,
  installment_id,
  installment_number,
  due_date,
  principal_due,
  interest_due,
  scheduled_amount,
  installment_status,
  -- Centraliza reglas de calidad de cuota observadas en el analisis.
  CASE
    WHEN installment_id IS NULL THEN NULL
    WHEN installment_quality_status != 'OK' THEN installment_quality_status
    WHEN payment_id IS NULL
     AND installment_status = 'LATE'
     AND installment_number = last_unpaid_scheduled_installment_number
      THEN 'STATUS_SHOULD_BE_DUE'
    ELSE 'OK'
  END AS installment_quality_status,
  payment_loan_id,
  payment_installment_id,
  payment_id,
  payment_date,
  payment_amount,
  payment_channel,
  payment_status,
  payment_quality_status,
  relationship_status
FROM relationship_enriched;
