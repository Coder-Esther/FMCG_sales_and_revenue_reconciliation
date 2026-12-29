-- Performance in 2025, using correct net sales (stage 6), not the raw sales report.
--
-- Choices made here:
--   * Credits count in the month of the original invoice.
--   * Cost: goods never delivered and goods the customer returned have no cost to us.
--     Damaged and expired goods still cost us money, so their cost stays in.
--   * Prices and costs both include VAT, as the data guide says, so the margin % is consistent.
--   * "Returns" are customer returns, damaged and expired goods. Short deliveries are not returns.


-- 1. One row per genuine invoice line --------------------------------------------------
CREATE OR REPLACE TABLE performance_lines AS
WITH credits AS (
    SELECT invoice_no, product_code,
           sum(amount) AS credited,
           coalesce(sum(amount)    FILTER (WHERE reason <> 'Short delivery'), 0) AS returns_value,
           coalesce(sum(qty_cases) FILTER (WHERE reason = 'Customer return'), 0) AS cases_returned
    FROM clean_credit_notes
    GROUP BY invoice_no, product_code
),
uncredited_shorts AS (
    SELECT reference AS invoice_no, product_code, sum(kes_value) AS short_value
    FROM sales_findings WHERE finding_type = 'Short delivery not credited'
    GROUP BY reference, product_code
)
SELECT s.invoice_no, s.product_code, s.distributor_id, s.sales_rep,
       date_trunc('month', s.invoice_date)::DATE AS month_start,
       s.line_total - greatest(s.calculation_effect, 0) AS sales_before_credits,
       coalesce(c.returns_value, 0) AS returns_value,
       s.line_total - greatest(s.calculation_effect, 0)
           - coalesce(c.credited, 0) - coalesce(u.short_value, 0) AS net_sales,
       (s.qty_cases - s.qty_short - coalesce(c.cases_returned, 0)) * p.unit_cost AS cost
FROM checked_sales AS s
JOIN clean_products AS p USING (product_code)
LEFT JOIN credits           AS c ON c.invoice_no = s.invoice_no AND c.product_code = s.product_code
LEFT JOIN uncredited_shorts AS u ON u.invoice_no = s.invoice_no AND u.product_code = s.product_code
WHERE NOT s.is_suspected_repeat;


-- 2. Payment speed: one row per receipt ----------------------------------------------------
-- A suspected double payment would count the same debt twice, so only the first is used.
CREATE OR REPLACE TABLE payment_speed AS
SELECT m.payment_id, m.invoice_no, m.distributor_id, m.amount,
       m.payment_date - b.invoice_date AS days_to_pay,
       m.payment_date - b.due_date     AS days_after_due
FROM payment_matches AS m
JOIN invoice_balances AS b USING (invoice_no)
WHERE m.status = 'Matched'
QUALIFY row_number() OVER (PARTITION BY m.invoice_no, m.amount ORDER BY m.payment_date, m.payment_id) = 1;


-- 3. One row per distributor. Each source is added up BEFORE joining, so nothing multiplies.
CREATE OR REPLACE TABLE performance_by_distributor AS
WITH sales AS (
    SELECT distributor_id, sum(sales_before_credits) AS sales_before_credits,
           sum(returns_value) AS returns_value, sum(net_sales) AS net_sales, sum(cost) AS cost
    FROM performance_lines GROUP BY distributor_id
),
targets AS (
    SELECT distributor_id, sum(sales_target) AS sales_target FROM clean_targets GROUP BY distributor_id
),
speed AS (
    -- Weighted by KES: a large payment counts for more than a small one.
    SELECT distributor_id, sum(amount) AS paid,
           sum(amount * days_to_pay) AS paid_x_days,
           coalesce(sum(amount) FILTER (WHERE days_after_due <= 0), 0) AS paid_on_time
    FROM payment_speed GROUP BY distributor_id
),
debt AS (
    SELECT distributor_id, total_overdue FROM customer_ageing
)
SELECT d.distributor_id, d.distributor_name, d.region, d.sales_rep, d.credit_days,
       t.sales_target, s.sales_before_credits, s.returns_value, s.net_sales, s.cost,
       p.paid, p.paid_x_days, p.paid_on_time, debt.total_overdue
FROM clean_distributors AS d
JOIN targets AS t USING (distributor_id)
JOIN sales   AS s USING (distributor_id)
JOIN speed   AS p USING (distributor_id)
JOIN debt         USING (distributor_id);


-- 4. Summaries. Percentages are always calculated from the added-up KES,
--    never by averaging other percentages.
CREATE OR REPLACE TABLE performance_summary AS
WITH groups AS (
    SELECT 'Total' AS view, 'All' AS name, * FROM performance_by_distributor
    UNION ALL SELECT 'Region', region, * FROM performance_by_distributor
    UNION ALL SELECT 'Sales rep', sales_rep, * FROM performance_by_distributor
    UNION ALL SELECT 'Distributor', distributor_name, * FROM performance_by_distributor
)
SELECT view, name,
       sum(sales_target) AS sales_target,
       sum(net_sales)    AS net_sales,
       round(100 * sum(net_sales)::DOUBLE / sum(sales_target), 1)               AS pct_of_target,
       sum(net_sales) - sum(cost)                                              AS gross_margin,
       round(100 * (sum(net_sales) - sum(cost))::DOUBLE / sum(net_sales), 1)   AS margin_pct,
       sum(returns_value)                                                      AS returns_value,
       round(100 * sum(returns_value)::DOUBLE / sum(sales_before_credits), 2)  AS returns_pct,
       round(sum(paid_x_days)::DOUBLE / sum(paid), 1)                          AS avg_days_to_pay,
       round(100 * sum(paid_on_time)::DOUBLE / sum(paid), 1)                   AS pct_paid_on_time,
       sum(total_overdue)                                                      AS overdue
FROM groups
GROUP BY view, name;

-- Products have no targets, and a payment covers a whole invoice, not one product.
CREATE OR REPLACE TABLE performance_by_product AS
SELECT p.product_code, p.product_name, p.category,
       sum(l.net_sales) AS net_sales,
       sum(l.net_sales) - sum(l.cost) AS gross_margin,
       round(100 * (sum(l.net_sales) - sum(l.cost))::DOUBLE / sum(l.net_sales), 1) AS margin_pct,
       sum(l.returns_value) AS returns_value,
       round(100 * sum(l.returns_value)::DOUBLE / sum(l.sales_before_credits), 2) AS returns_pct
FROM performance_lines AS l JOIN clean_products AS p USING (product_code)
GROUP BY p.product_code, p.product_name, p.category;

CREATE OR REPLACE TABLE performance_by_month AS
WITH sales AS (
    SELECT month_start, sum(net_sales) AS net_sales, sum(cost) AS cost
    FROM performance_lines GROUP BY month_start
),
targets AS (
    SELECT month_start, sum(sales_target) AS sales_target FROM clean_targets GROUP BY month_start
)
SELECT t.month_start, t.sales_target, s.net_sales,
       round(100 * s.net_sales::DOUBLE / t.sales_target, 1) AS pct_of_target,
       round(100 * (s.net_sales - s.cost)::DOUBLE / s.net_sales, 1) AS margin_pct
FROM targets AS t JOIN sales AS s USING (month_start);
