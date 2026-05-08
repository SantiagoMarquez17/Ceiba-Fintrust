-- BigQuery DDL para la capa staging de FinTrust.
-- Staging conserva una version limpia, estandarizada y actual de raw.

CREATE TABLE IF NOT EXISTS staging_fintrust.stg_customers (
  customer_id STRING,
  full_name STRING,
  city STRING,
  segment STRING,
  monthly_income NUMERIC,
  created_at DATE,
  source_fingerprint INT64,
  updated_at TIMESTAMP
);

CREATE TABLE IF NOT EXISTS staging_fintrust.stg_loans (
  loan_id STRING,
  customer_id STRING,
  origination_date DATE,
  principal_amount NUMERIC,
  annual_rate NUMERIC,
  term_months INT64,
  loan_status STRING,
  product_type STRING,
  source_fingerprint INT64,
  created_at TIMESTAMP,
  updated_at TIMESTAMP
);

CREATE TABLE IF NOT EXISTS staging_fintrust.stg_installments (
  installment_id STRING,
  loan_id STRING,
  installment_number INT64,
  due_date DATE,
  principal_due NUMERIC,
  interest_due NUMERIC,
  installment_status STRING,
  source_fingerprint INT64,
  created_at TIMESTAMP,
  updated_at TIMESTAMP
);

CREATE TABLE IF NOT EXISTS staging_fintrust.stg_payments (
  payment_id STRING,
  loan_id STRING,
  installment_id STRING,
  payment_date DATE,
  payment_amount NUMERIC,
  payment_channel STRING,
  payment_status STRING,
  created_at TIMESTAMP,
  source_fingerprint INT64,
  updated_at TIMESTAMP
);
