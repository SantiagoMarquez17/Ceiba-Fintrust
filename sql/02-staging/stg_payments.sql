-- Limpieza e incrementalidad de payments desde raw hacia staging.
-- raw.loaded_at se expone como created_at en staging.

-- Normaliza texto para evitar diferencias por espacios o mayusculas.
CREATE TEMP FUNCTION clean_text(value STRING)
RETURNS STRING
AS (
  CASE
    WHEN value IS NULL THEN NULL
    ELSE UPPER(REGEXP_REPLACE(TRIM(value), r'\s+', ' '))
  END
);

MERGE staging_fintrust.stg_payments AS target
USING (
  WITH cleaned AS (
    -- Limpia claves y atributos descriptivos antes de comparar contra staging.
    SELECT
      UPPER(TRIM(payment_id)) AS payment_id,
      UPPER(TRIM(loan_id)) AS loan_id,
      UPPER(TRIM(installment_id)) AS installment_id,
      payment_date,
      payment_amount,
      clean_text(payment_channel) AS payment_channel,
      clean_text(payment_status) AS payment_status,
      loaded_at AS created_at
    FROM raw_fintrust.payments
    WHERE payment_id IS NOT NULL
  ),
  deduplicated AS (
    -- Si raw trae duplicados por pago, conserva la version mas reciente.
    SELECT *
    FROM cleaned
    QUALIFY ROW_NUMBER() OVER (
      PARTITION BY payment_id
      ORDER BY created_at DESC, payment_date DESC
    ) = 1
  )
  SELECT
    payment_id,
    loan_id,
    installment_id,
    payment_date,
    payment_amount,
    payment_channel,
    payment_status,
    created_at,
    -- Huella del registro para detectar inserciones o cambios.
    FARM_FINGERPRINT(TO_JSON_STRING(STRUCT(
      payment_id,
      loan_id,
      installment_id,
      payment_date,
      payment_amount,
      payment_channel,
      payment_status
    ))) AS source_fingerprint
  FROM deduplicated
) AS source
ON target.payment_id = source.payment_id

WHEN MATCHED AND target.source_fingerprint IS DISTINCT FROM source.source_fingerprint THEN
  UPDATE SET
    loan_id = source.loan_id,
    installment_id = source.installment_id,
    payment_date = source.payment_date,
    payment_amount = source.payment_amount,
    payment_channel = source.payment_channel,
    payment_status = source.payment_status,
    created_at = source.created_at,
    source_fingerprint = source.source_fingerprint,
    updated_at = CURRENT_TIMESTAMP()

WHEN NOT MATCHED THEN
  INSERT (
    payment_id,
    loan_id,
    installment_id,
    payment_date,
    payment_amount,
    payment_channel,
    payment_status,
    created_at,
    source_fingerprint,
    updated_at
  )
  VALUES (
    source.payment_id,
    source.loan_id,
    source.installment_id,
    source.payment_date,
    source.payment_amount,
    source.payment_channel,
    source.payment_status,
    source.created_at,
    source.source_fingerprint,
    CURRENT_TIMESTAMP()
  );
