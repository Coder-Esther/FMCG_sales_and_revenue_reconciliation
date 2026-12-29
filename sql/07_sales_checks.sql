-- Compares every clean invoice line with the price list, the approved discount,
-- its own arithmetic and the delivery.

-- 1. Deliveries added up to one row per invoice and product BEFORE joining,
--    so that two deliveries of one line could never double the sale.
CREATE OR REPLACE TABLE delivered_lines AS
SELECT invoice_no, product_code, sum(qty_delivered) AS qty_delivered
FROM clean_deliveries
WHERE invoice_no IS NOT NULL
GROUP BY invoice_no, product_code;

-- 2. One row per invoice line, with everything needed for the checks beside it.
CREATE OR REPLACE TABLE checked_sales AS
WITH joined AS (
    SELECT
        s.*,
        p.list_price,
        d.approved_discount_pct,
        del.qty_delivered,
        i.has_delivery,
        i.is_suspected_repeat,
        (s.qty_cases * s.unit_price * (100 - s.discount_pct) / 100)::DECIMAL(18,2) AS correct_calculation
    FROM clean_sales AS s
    -- ASOF picks the latest price on or before the invoice date.
    ASOF LEFT JOIN clean_price_list AS p
        ON s.product_code = p.product_code AND s.invoice_date >= p.effective_from
    LEFT JOIN clean_distributors AS d ON d.distributor_id = s.distributor_id
    LEFT JOIN delivered_lines AS del
        ON del.invoice_no = s.invoice_no AND del.product_code = s.product_code
    LEFT JOIN clean_invoices AS i ON i.invoice_no = s.invoice_no
)
SELECT
    *,
    -- What the line should be: list price less the approved discount.
    (qty_cases * list_price * (100 - approved_discount_pct) / 100)::DECIMAL(18,2) AS expected_total,

    -- Three effects that explain any gap. Minus = billed too little, plus = billed too much.
    (qty_cases * (unit_price - list_price) * (100 - discount_pct) / 100)::DECIMAL(18,2) AS price_effect,
    (-qty_cases * list_price * (discount_pct - approved_discount_pct) / 100)::DECIMAL(18,2) AS discount_effect,
    line_total - correct_calculation AS calculation_effect,

    -- Goods billed but not delivered. If the whole invoice has no delivery it is handled separately.
    CASE WHEN has_delivery THEN qty_cases - coalesce(qty_delivered, 0) ELSE 0 END AS qty_short,
    CASE WHEN has_delivery
         THEN ((qty_cases - coalesce(qty_delivered, 0)) * unit_price * (100 - discount_pct) / 100)::DECIMAL(18,2)
         ELSE 0 END AS short_value
FROM joined;

-- 3. Credit notes against the line they refer to.
CREATE OR REPLACE TABLE checked_credit_notes AS
SELECT c.*,
       s.distributor_id,
       (c.qty_cases * s.unit_price * (100 - s.discount_pct) / 100)::DECIMAL(18,2) AS expected_amount,
       s.qty_short
FROM clean_credit_notes AS c
LEFT JOIN checked_sales AS s USING (invoice_no, product_code);

-- 4. One row per finding. kes_value is always positive; "category" says what it means.
CREATE OR REPLACE TABLE sales_findings AS
SELECT 'Old price used' AS finding_type, 'Under-billing' AS category,
       invoice_no AS reference, product_code, distributor_id, sales_rep, invoice_date AS finding_date,
       -price_effect AS kes_value,
       'Billed ' || unit_price || ', list price ' || list_price AS evidence
FROM checked_sales WHERE unit_price < list_price

UNION ALL
SELECT 'Discount above approved', 'Under-billing',
       invoice_no, product_code, distributor_id, sales_rep, invoice_date, -discount_effect,
       'Given ' || discount_pct || '%, approved ' || approved_discount_pct || '%'
FROM checked_sales WHERE discount_pct > approved_discount_pct

UNION ALL
SELECT 'Line total too low', 'Under-billing',
       invoice_no, product_code, distributor_id, sales_rep, invoice_date, -calculation_effect,
       'Billed ' || line_total || ', should calculate to ' || correct_calculation
FROM checked_sales WHERE calculation_effect < 0

UNION ALL
SELECT 'Line total too high', 'Overstated sales',
       invoice_no, product_code, distributor_id, sales_rep, invoice_date, calculation_effect,
       'Billed ' || line_total || ', should calculate to ' || correct_calculation
FROM checked_sales WHERE calculation_effect > 0

UNION ALL
SELECT 'Short delivery not credited', 'Overstated sales',
       s.invoice_no, s.product_code, s.distributor_id, s.sales_rep, s.invoice_date, s.short_value,
       'Billed ' || s.qty_cases || ' cases, delivered ' || coalesce(s.qty_delivered, 0) || ', no credit note'
FROM checked_sales AS s
WHERE s.qty_short > 0
  AND NOT EXISTS (SELECT 1 FROM clean_credit_notes AS c
                  WHERE c.invoice_no = s.invoice_no AND c.product_code = s.product_code
                    AND c.reason = 'Short delivery')

UNION ALL
SELECT 'Suspected repeat invoice', 'Overstated sales',
       invoice_no, NULL, distributor_id, sales_rep, invoice_date, invoice_total,
       'Same customer and basket as ' || repeats_invoice_no || ', no delivery'
FROM clean_invoices WHERE is_suspected_repeat

UNION ALL
-- Not on any invoice, so valued at list price less the approved discount.
SELECT 'Delivery with no invoice', 'Possible under-billing',
       v.delivery_note_no, v.product_code, v.distributor_id, d.sales_rep, v.delivery_date,
       (v.qty_delivered * p.list_price * (100 - d.approved_discount_pct) / 100)::DECIMAL(18,2),
       v.qty_delivered || ' cases delivered, no invoice line for this customer and product 1 to 3 days before'
FROM clean_deliveries AS v
ASOF LEFT JOIN clean_price_list AS p
    ON v.product_code = p.product_code AND v.delivery_date >= p.effective_from
LEFT JOIN clean_distributors AS d ON d.distributor_id = v.distributor_id
WHERE v.invoice_no IS NULL
  AND NOT EXISTS (SELECT 1 FROM clean_sales AS s
                  WHERE s.distributor_id = v.distributor_id AND s.product_code = v.product_code
                    AND v.delivery_date - s.invoice_date BETWEEN 1 AND 3)

UNION ALL
SELECT 'Invoiced at year-end, not yet delivered', 'Timing',
       invoice_no, NULL, distributor_id, sales_rep, invoice_date, invoice_total,
       'Invoice dated ' || invoice_date || ', no delivery recorded by 31 December'
FROM clean_invoices WHERE NOT has_delivery AND NOT is_suspected_repeat;

CREATE OR REPLACE TABLE sales_check_summary AS
SELECT category, finding_type, count(*) AS findings, sum(kes_value) AS kes_value
FROM sales_findings
GROUP BY category, finding_type
ORDER BY category, kes_value DESC;

-- 5. Discount pattern by rep. The rate matters because some reps have more lines than others.
CREATE OR REPLACE TABLE discount_by_rep AS
SELECT sales_rep, count(*) AS invoice_lines,
       count(*) FILTER (WHERE discount_pct > approved_discount_pct) AS lines_above_approved,
       round(100.0 * count(*) FILTER (WHERE discount_pct > approved_discount_pct) / count(*), 2) AS pct_of_lines,
       coalesce(-sum(discount_effect) FILTER (WHERE discount_pct > approved_discount_pct), 0) AS kes_value
FROM checked_sales
GROUP BY sales_rep
ORDER BY kes_value DESC;

-- 6. Join control: rows and KES must not change.
CREATE OR REPLACE TABLE sales_check_control AS
SELECT 'Sales lines' AS joined_data,
       (SELECT count(*) FROM clean_sales) AS rows_before,
       (SELECT count(*) FROM checked_sales) AS rows_after,
       (SELECT sum(line_total) FROM clean_sales) AS kes_before,
       (SELECT sum(line_total) FROM checked_sales) AS kes_after
UNION ALL
SELECT 'Credit notes',
       (SELECT count(*) FROM clean_credit_notes), (SELECT count(*) FROM checked_credit_notes),
       (SELECT sum(amount) FROM clean_credit_notes), (SELECT sum(amount) FROM checked_credit_notes);

-- 7. Credit notes by reason: is the amount right, and does it match a real short delivery?
CREATE OR REPLACE TABLE credit_note_summary AS
SELECT reason, count(*) AS credit_notes, sum(amount) AS kes_value,
       count(*) FILTER (WHERE amount <> expected_amount) AS wrong_amount,
       count(*) FILTER (WHERE reason = 'Short delivery' AND qty_cases <> qty_short) AS quantity_not_short
FROM checked_credit_notes
GROUP BY reason
ORDER BY kes_value DESC;
