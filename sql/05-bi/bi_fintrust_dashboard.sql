-- Tabla final para conexion desde Power BI, Tableau o Looker.
-- Consolida el detalle DQ con KPIs preagrupados de negocio.

DROP VIEW IF EXISTS analytics_fintrust.vw_bi_fintrust_dashboard;

CREATE OR REPLACE TABLE analytics_fintrust.bi_fintrust_dashboard AS
WITH base AS (
  -- Fuente granular con marcas de calidad y relacion.
  SELECT
    *,
    EXTRACT(YEAR FROM origination_date) AS origination_year,
    EXTRACT(MONTH FROM origination_date) AS origination_month,
    FORMAT_DATE('%Y-%m', origination_date) AS origination_period,
    EXTRACT(YEAR FROM due_date) AS due_year,
    EXTRACT(MONTH FROM due_date) AS due_month,
    FORMAT_DATE('%Y-%m', due_date) AS due_period,
    EXTRACT(YEAR FROM payment_date) AS payment_year,
    EXTRACT(MONTH FROM payment_date) AS payment_month,
    FORMAT_DATE('%Y-%m', payment_date) AS payment_period
  FROM analytics_fintrust.dq_table_relationships_detail
)
SELECT
  b.customer_id,
  b.full_name,
  b.city,
  b.segment,
  b.monthly_income,
  b.loan_id,
  b.origination_date,
  b.origination_year,
  b.origination_month,
  b.origination_period,
  b.principal_amount,
  b.annual_rate,
  b.term_months,
  b.loan_status,
  b.product_type,
  b.customer_loan_status,
  b.installment_loan_id,
  b.installment_id,
  b.installment_number,
  b.due_date,
  b.due_year,
  b.due_month,
  b.due_period,
  b.principal_due,
  b.interest_due,
  b.scheduled_amount,
  b.installment_status,
  b.installment_quality_status,
  b.payment_loan_id,
  b.payment_installment_id,
  b.payment_id,
  b.payment_date,
  b.payment_year,
  b.payment_month,
  b.payment_period,
  b.payment_amount,
  b.payment_channel,
  b.payment_status,
  b.payment_quality_status,
  b.relationship_status,
  d.grouped_daily_disbursement_loan_count,
  d.grouped_daily_disbursement_amount,
  d.grouped_daily_avg_disbursement_amount,
  c.confirmed_payment_count AS grouped_daily_confirmed_payment_count,
  c.total_collection_amount AS grouped_daily_total_collection_amount,
  c.overdue_collection_amount AS grouped_daily_overdue_collection_amount,
  c.unmatched_collection_amount AS grouped_daily_unmatched_collection_amount,
  p.as_of_date AS grouped_portfolio_as_of_date,
  p.loan_count AS grouped_cohort_loan_count,
  p.installment_count AS grouped_cohort_installment_count,
  p.current_portfolio_amount AS grouped_cohort_current_portfolio_amount,
  p.overdue_portfolio_amount AS grouped_cohort_overdue_portfolio_amount,
  p.total_outstanding_amount AS grouped_cohort_total_outstanding_amount,
  p.overdue_portfolio_ratio AS grouped_cohort_overdue_portfolio_ratio,
  t.pending_balance AS grouped_credit_pending_balance,
  t.overdue_balance AS grouped_credit_overdue_balance,
  t.max_days_past_due AS grouped_credit_max_days_past_due,
  t.overdue_installment_count AS grouped_credit_overdue_installment_count,
  t.credit_overdue_rank AS grouped_credit_overdue_rank
FROM base AS b
LEFT JOIN analytics_fintrust.kpi_daily_disbursement AS d
  ON b.origination_date = d.origination_date
 AND b.city = d.city
 AND b.segment = d.segment
LEFT JOIN analytics_fintrust.kpi_daily_collection AS c
  ON b.payment_date = c.payment_date
LEFT JOIN analytics_fintrust.kpi_portfolio_by_cohort AS p
  ON b.origination_period = p.origination_period
LEFT JOIN analytics_fintrust.kpi_top_overdue_credits AS t
  ON b.loan_id = t.loan_id;
