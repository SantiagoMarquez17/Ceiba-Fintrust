-- Limpieza e incrementalidad de installments desde raw hacia staging.

-- Normaliza texto para evitar diferencias por espacios o mayusculas.
CREATE TEMP FUNCTION clean_text(value STRING)
RETURNS STRING
AS (
  CASE
    WHEN value IS NULL THEN NULL
    ELSE UPPER(REGEXP_REPLACE(TRIM(value), r'\s+', ' '))
  END
);

MERGE staging_fintrust.stg_installments AS target
USING (
  WITH cleaned AS (
    -- Limpia claves y atributos descriptivos antes de comparar contra staging.
    SELECT
      UPPER(TRIM(installment_id)) AS installment_id,
      UPPER(TRIM(loan_id)) AS loan_id,
      installment_number,
      due_date,
      principal_due,
      interest_due,
      clean_text(installment_status) AS installment_status
    FROM raw_fintrust.installments
    WHERE installment_id IS NOT NULL
  ),
  deduplicated AS (
    -- Si raw trae duplicados por cuota, conserva la version mas reciente.
    SELECT *
    FROM cleaned
    QUALIFY ROW_NUMBER() OVER (
      PARTITION BY installment_id
      ORDER BY due_date DESC, installment_number DESC
    ) = 1
  )
  SELECT
    installment_id,
    loan_id,
    installment_number,
    due_date,
    principal_due,
    interest_due,
    installment_status,
    -- Huella del registro para detectar inserciones o cambios.
    FARM_FINGERPRINT(TO_JSON_STRING(STRUCT(
      installment_id,
      loan_id,
      installment_number,
      due_date,
      principal_due,
      interest_due,
      installment_status
    ))) AS source_fingerprint
  FROM deduplicated
) AS source
ON target.installment_id = source.installment_id

WHEN MATCHED AND target.source_fingerprint IS DISTINCT FROM source.source_fingerprint THEN
  UPDATE SET
    loan_id = source.loan_id,
    installment_number = source.installment_number,
    due_date = source.due_date,
    principal_due = source.principal_due,
    interest_due = source.interest_due,
    installment_status = source.installment_status,
    source_fingerprint = source.source_fingerprint,
    updated_at = CURRENT_TIMESTAMP()

WHEN NOT MATCHED THEN
  INSERT (
    installment_id,
    loan_id,
    installment_number,
    due_date,
    principal_due,
    interest_due,
    installment_status,
    source_fingerprint,
    created_at,
    updated_at
  )
  VALUES (
    source.installment_id,
    source.loan_id,
    source.installment_number,
    source.due_date,
    source.principal_due,
    source.interest_due,
    source.installment_status,
    source.source_fingerprint,
    CURRENT_TIMESTAMP(),
    CURRENT_TIMESTAMP()
  );
