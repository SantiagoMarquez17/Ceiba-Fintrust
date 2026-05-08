-- Limpieza e incrementalidad de customers desde raw hacia staging.

-- Normaliza texto para evitar diferencias por espacios, mayusculas o acentos.
CREATE TEMP FUNCTION clean_text(value STRING, remove_accents BOOL)
RETURNS STRING
AS (
  CASE
    WHEN value IS NULL THEN NULL
    WHEN remove_accents THEN UPPER(
      REGEXP_REPLACE(
        REGEXP_REPLACE(NORMALIZE(TRIM(value), NFD), r'\p{M}', ''),
        r'\s+',
        ' '
      )
    )
    ELSE UPPER(REGEXP_REPLACE(TRIM(value), r'\s+', ' '))
  END
);

MERGE staging_fintrust.stg_customers AS target
USING (
  WITH cleaned AS (
    -- Limpia claves y atributos descriptivos antes de comparar contra staging.
    SELECT
      UPPER(TRIM(customer_id)) AS customer_id,
      clean_text(full_name, TRUE) AS full_name,
      clean_text(city, TRUE) AS city,
      clean_text(segment, FALSE) AS segment,
      monthly_income,
      created_at
    FROM raw_fintrust.customers
    WHERE customer_id IS NOT NULL
  ),
  deduplicated AS (
    -- Si raw trae duplicados por cliente, conserva la version mas reciente.
    SELECT *
    FROM cleaned
    QUALIFY ROW_NUMBER() OVER (
      PARTITION BY customer_id
      ORDER BY created_at DESC
    ) = 1
  )
  SELECT
    customer_id,
    full_name,
    city,
    segment,
    monthly_income,
    created_at,
    -- Huella del registro para detectar inserciones o cambios.
    FARM_FINGERPRINT(TO_JSON_STRING(STRUCT(
      customer_id,
      full_name,
      city,
      segment,
      monthly_income,
      created_at
    ))) AS source_fingerprint
  FROM deduplicated
) AS source
ON target.customer_id = source.customer_id

WHEN MATCHED AND target.source_fingerprint IS DISTINCT FROM source.source_fingerprint THEN
  UPDATE SET
    full_name = source.full_name,
    city = source.city,
    segment = source.segment,
    monthly_income = source.monthly_income,
    created_at = source.created_at,
    source_fingerprint = source.source_fingerprint,
    updated_at = CURRENT_TIMESTAMP()

WHEN NOT MATCHED THEN
  INSERT (
    customer_id,
    full_name,
    city,
    segment,
    monthly_income,
    created_at,
    source_fingerprint,
    updated_at
  )
  VALUES (
    source.customer_id,
    source.full_name,
    source.city,
    source.segment,
    source.monthly_income,
    source.created_at,
    source.source_fingerprint,
    CURRENT_TIMESTAMP()
  );
