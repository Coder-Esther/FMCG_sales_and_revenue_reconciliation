-- Tables for Power BI. Dimensions describe things (who, what, when); facts hold the numbers.
-- Every dimension has a unique key, and each fact links to dimensions, never to another fact.

-- Dimensions ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE dim_date AS
SELECT d::DATE AS date,
       year(d) AS year,
       'Q' || quarter(d) AS quarter,
       month(d) AS month_number,
       strftime(d, '%b') AS month_name,
       date_trunc('month', d)::DATE AS month_start
FROM range(DATE '2025-01-01', DATE '2026-01-01', INTERVAL 1 DAY) AS t(d);

CREATE OR REPLACE TABLE dim_distributor AS
SELECT distributor_id, distributor_name, county, region, sales_rep, credit_days, approved_discount_pct
FROM clean_distributors;

CREATE OR REPLACE TABLE dim_product AS
SELECT product_code, product_name, category AS product_category FROM clean_products;

CREATE OR REPLACE TABLE dim_exception_type AS
SELECT DISTINCT e.exception_type, e.category AS exception_category, a.strength, a.suggested_action
FROM exceptions AS e JOIN exception_actions AS a USING (exception_type);

CREATE OR REPLACE TABLE dim_age_band AS
SELECT * FROM (VALUES (0, 'Paid'), (1, 'Not due'), (2, '1-30 days'), (3, '31-60 days'),
                      (4, '61-90 days'), (5, 'Over 90 days')) AS t(age_band_id, age_band);

-- Facts ----------------------------------------------------------------------------------
-- One row per genuine invoice line.
CREATE OR REPLACE TABLE fact_sales AS
SELECT i.invoice_date, l.distributor_id, l.product_code, l.invoice_no,
       l.sales_before_credits, l.returns_value, l.net_sales, l.cost
FROM performance_lines AS l JOIN clean_invoices AS i USING (invoice_no);

-- One row per genuine invoice, with its balance at 31 December 2025.
CREATE OR REPLACE TABLE fact_invoices AS
SELECT b.invoice_no, b.invoice_date, b.due_date, b.distributor_id,
       b.correct_amount, b.received, b.unpaid, b.overpaid, b.has_delivery,
       coalesce(a.days_overdue, 0) AS days_overdue,
       coalesce(left(a.age_band, 1)::INTEGER, 0) AS age_band_id
FROM invoice_balances AS b LEFT JOIN invoice_ageing AS a USING (invoice_no)
WHERE NOT b.is_suspected_repeat;

-- One row per receipt. used_for_speed is 0 for suspected double payments and unmatched receipts.
CREATE OR REPLACE TABLE fact_payments AS
SELECT m.payment_id, m.payment_date, m.distributor_id, m.invoice_no, m.channel, m.amount,
       m.status, m.method, m.confidence, s.days_to_pay, s.days_after_due,
       CASE WHEN s.payment_id IS NULL THEN 0 ELSE 1 END AS used_for_speed
FROM payment_matches AS m LEFT JOIN payment_speed AS s USING (payment_id);

-- One row per distributor per month, dated the first of the month.
CREATE OR REPLACE TABLE fact_targets AS
SELECT month_start, distributor_id, sales_target FROM clean_targets;

CREATE OR REPLACE TABLE fact_exceptions AS
SELECT exception_id, exception_date, distributor_id, exception_type, reference, kes_value, evidence
FROM exceptions;

-- Not linked to anything: the bridges are fixed totals, so slicers must not change them.
-- The number at the start of step_label keeps the steps in order.
CREATE OR REPLACE TABLE bridge_steps_pbi AS
SELECT bridge, left(bridge, 1) || '.' || step_no || ' ' || step AS step_label,
       kind, kes, running_total, difference
FROM bridges;

-- What the dashboard should show with no filters ---------------------------------------------
-- Calculated from the exported tables only, the same way the DAX measures do it.
CREATE OR REPLACE TABLE dashboard_check_values AS
WITH s AS (SELECT sum(net_sales) AS net, sum(cost) AS cost, sum(returns_value) AS ret,
                  sum(sales_before_credits) AS before_credits FROM fact_sales),
     p AS (SELECT sum(amount) FILTER (WHERE status <> 'Reversed') AS valid,
                  sum(amount) FILTER (WHERE status = 'Review') AS review,
                  sum(amount) FILTER (WHERE used_for_speed = 1) AS speed_kes,
                  sum(amount * days_to_pay) FILTER (WHERE used_for_speed = 1) AS x_days,
                  sum(amount * days_after_due) FILTER (WHERE used_for_speed = 1) AS x_late,
                  sum(amount) FILTER (WHERE used_for_speed = 1 AND days_after_due <= 0) AS on_time
           FROM fact_payments),
     i AS (SELECT sum(unpaid) AS unpaid, sum(overpaid) AS overpaid,
                  sum(unpaid) FILTER (WHERE days_overdue > 0) AS overdue,
                  sum(unpaid) FILTER (WHERE days_overdue > 90) AS over_90,
                  count(DISTINCT distributor_id) FILTER (WHERE days_overdue > 0) AS late_customers
           FROM fact_invoices),
     t AS (SELECT sum(sales_target) AS target FROM fact_targets),
     e AS (SELECT count(*) AS n,
                  sum(kes_value) FILTER (WHERE exception_category = 'Under-billing') AS under_billing,
                  sum(kes_value) FILTER (WHERE exception_category = 'Possible under-billing') AS possible,
                  sum(kes_value) FILTER (WHERE exception_category = 'Overstated sales') AS sales,
                  sum(kes_value) FILTER (WHERE exception_category = 'Overstated receipts') AS receipts
           FROM fact_exceptions JOIN dim_exception_type USING (exception_type)),
     b AS (SELECT max(abs(difference)) AS diff FROM bridge_steps_pbi)
SELECT u.* FROM s, p, i, t, e, b, LATERAL (VALUES
    (1,  'Net Sales',               s.net::DOUBLE),
    (2,  'Sales Target',            t.target::DOUBLE),
    (3,  'Target %',                s.net::DOUBLE / t.target),
    (4,  'Gross Margin',            (s.net - s.cost)::DOUBLE),
    (5,  'Margin %',                (s.net - s.cost)::DOUBLE / s.net),
    (6,  'Returns KES',             s.ret::DOUBLE),
    (7,  'Returns %',               s.ret::DOUBLE / s.before_credits),
    (8,  'Valid Receipts',          p.valid::DOUBLE),
    (9,  'Receipts To Review',      p.review::DOUBLE),
    (10, 'Avg Days To Pay',         p.x_days::DOUBLE / p.speed_kes),
    (11, 'Avg Days Late',           p.x_late::DOUBLE / p.speed_kes),
    (12, 'Paid On Time %',          p.on_time::DOUBLE / p.speed_kes),
    (13, 'Unpaid Total',            i.unpaid::DOUBLE),
    (14, 'Overdue',                 i.overdue::DOUBLE),
    (15, 'Overdue %',               i.overdue::DOUBLE / i.unpaid),
    (16, 'Over 90 Days',            i.over_90::DOUBLE),
    (17, 'Customers Overdue',       i.late_customers::DOUBLE),
    (18, 'May Owe Customers',       i.overpaid::DOUBLE),
    (19, 'Under-billing',           e.under_billing::DOUBLE),
    (20, 'Possible Under-billing',  e.possible::DOUBLE),
    (21, 'Overstated Sales',        e.sales::DOUBLE),
    (22, 'Overstated Receipts',     e.receipts::DOUBLE),
    (23, 'Exception Count',         e.n::DOUBLE),
    (24, 'Bridge Check',            b.diff::DOUBLE)
) AS u(no, measure, value);
