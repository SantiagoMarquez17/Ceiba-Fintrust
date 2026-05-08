-- Limpieza e incrementalidad de loans desde raw hacia staging.

-- Normaliza texto para evitar diferencias por espacios o mayusculas.
CREATE TEMP FUNCTION clean_text(value STRING)
RETURNS STRING
AS (
  CASE
    WHEN value IS NULL THEN NULL
    ELSE UPPER(REGEXP_REPLACE(TRIM(value), r'\s+', ' '))
  END
);

MERGE staging_fintrust.stg_loans AS target
USING (
  WITH cleaned AS (
    -- Limpia claves y atributos descriptivos antes de comparar contra staging.
    SELECT
      UPPER(TRIM(loan_id)) AS loan_id,
      UPPER(TRIM(customer_id)) AS customer_id,
      origination_date,
      principal_amount,
      annual_rate,
      term_months,
      clean_text(loan_status) AS loan_status,
      clean_text(product_type) AS product_type
    FROM raw_fintrust.loans
    WHERE loan_id IS NOT NULL
  ),
  deduplicated AS (
    -- Si raw trae duplicados por credito, conserva la version mas reciente.
    SELECT *
    FROM cleaned
    QUALIFY ROW_NUMBER() OVER (
      PARTITION BY loan_id
      ORDER BY origination_date DESC
    ) = 1
  )
  SELECT
    loan_id,
    customer_id,
    origination_date,
    principal_amount,
    annual_rate,
    term_months,
    loan_status,
    product_type,
    -- Huella del registro para detectar inserciones o cambios.
    FARM_FINGERPRINT(TO_JSON_STRING(STRUCT(
      loan_id,
      customer_id,
      origination_date,
      principal_amount,
      annual_rate,
      term_months,
      loan_status,
      product_type
    ))) AS source_fingerprint
  FROM deduplicated
) AS source
ON target.loan_id = source.loan_id

WHEN MATCHED AND target.source_fingerprint IS DISTINCT FROM source.source_fingerprint THEN
  UPDATE SET
    customer_id = source.customer_id,
    origination_date = source.origination_date,
    principal_amount = source.principal_amount,
    annual_rate = source.annual_rate,
    term_months = source.term_months,
    loan_status = source.loan_status,
    product_type = source.product_type,
    source_fingerprint = source.source_fingerprint,
    updated_at = CURRENT_TIMESTAMP()

WHEN NOT MATCHED THEN
  INSERT (
    loan_id,
    customer_id,
    origination_date,
    principal_amount,
    annual_rate,
    term_months,
    loan_status,
    product_type,
    source_fingerprint,
    created_at,
    updated_at
  )
  VALUES (
    source.loan_id,
    source.customer_id,
    source.origination_date,
    source.principal_amount,
    source.annual_rate,
    source.term_months,
    source.loan_status,
    source.product_type,
    source.source_fingerprint,
    CURRENT_TIMESTAMP(),
    CURRENT_TIMESTAMP()
  );
