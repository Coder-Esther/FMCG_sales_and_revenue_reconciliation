-- Reconciles sales, receipts, deliveries and debt at 31 December 2025.
--
-- Decisions used here (each can be changed by the finance manager):
--   * Suspected repeat invoices are taken out of sales.
--   * Short deliveries reduce sales even if no credit note was raised.
--   * Year-end invoices with no delivery stay in sales but are shown separately.
--   * Under-billing is NOT added to sales or debt, because it was never invoiced.


-- 1. One row per invoice: what was billed, what is correct, what was received ----------

CREATE OR REPLACE TABLE invoice_balances AS
WITH overcharges AS (
    SELECT invoice_no, sum(calculation_effect) AS overcharge
    FROM checked_sales WHERE calculation_effect > 0
    GROUP BY invoice_no
),
receipts AS (
    SELECT invoice_no, sum(amount) AS received
    FROM payment_matches WHERE status = 'Matched'
    GROUP BY invoice_no
),
corrected AS (
    SELECT i.invoice_no, i.distributor_id, inv.sales_rep, i.invoice_date,
           i.invoice_date + d.credit_days AS due_date,
           inv.has_delivery, i.is_suspected_repeat,
           i.invoice_total, i.credited, i.short_value,
           coalesce(o.overcharge, 0) AS overcharge,
           CASE WHEN i.is_suspected_repeat THEN 0
                ELSE i.invoice_total - coalesce(o.overcharge, 0) - i.credited - i.short_value
           END AS correct_amount,
           coalesce(r.received, 0) AS received
    FROM invoice_due AS i
    JOIN clean_invoices     AS inv USING (invoice_no)
    JOIN clean_distributors AS d   ON d.distributor_id = i.distributor_id
    LEFT JOIN overcharges   AS o   USING (invoice_no)
    LEFT JOIN receipts      AS r   USING (invoice_no)
)
SELECT *,
       greatest(correct_amount - received, 0) AS unpaid,    -- the customer owes us
       greatest(received - correct_amount, 0) AS overpaid   -- we may owe the customer
FROM corrected;


-- 2. The bridges ------------------------------------------------------------------------
-- 'start' and 'change' rows are added up in order.
-- 'total' rows are calculated separately, from different tables, and must agree.

CREATE OR REPLACE TABLE bridge_steps AS

-- Bridge 1: raw sales to correct net sales
SELECT '1. Sales' AS bridge, 1 AS step_no, 'start' AS kind, 'Sales in the raw invoice file' AS step,
       (SELECT sum(line_total::DECIMAL(18,2)) FROM raw_sales_invoices) AS kes
UNION ALL SELECT '1. Sales', 2, 'change', 'Remove exact copies of invoice lines',
       (SELECT -sum(line_total::DECIMAL(18,2)) FROM removed_sales_copies)
UNION ALL SELECT '1. Sales', 3, 'change', 'Remove suspected repeat invoices',
       (SELECT -sum(kes_value) FROM sales_findings WHERE finding_type = 'Suspected repeat invoice')
UNION ALL SELECT '1. Sales', 4, 'change', 'Correct line totals that were too high',
       (SELECT -sum(kes_value) FROM sales_findings WHERE finding_type = 'Line total too high')
UNION ALL SELECT '1. Sales', 5, 'change', 'Less credit notes issued',
       (SELECT -sum(amount) FROM clean_credit_notes)
UNION ALL SELECT '1. Sales', 6, 'change', 'Less short deliveries with no credit note',
       (SELECT -sum(kes_value) FROM sales_findings WHERE finding_type = 'Short delivery not credited')
UNION ALL SELECT '1. Sales', 7, 'total', 'Correct net sales',
       (SELECT sum(correct_amount) FROM invoice_balances)

-- Bridge 2: raw receipts to valid receipts, then where that money went
UNION ALL SELECT '2. Receipts', 1, 'start', 'Receipts in the raw M-Pesa and bank files',
       (SELECT sum(amount::DECIMAL(18,2)) FROM raw_mpesa_payments)
     + (SELECT sum(credit_amount::DECIMAL(18,2)) FROM raw_bank_payments)
UNION ALL SELECT '2. Receipts', 2, 'change', 'Remove exact copies of M-Pesa rows',
       (SELECT -sum(amount::DECIMAL(18,2)) FROM removed_mpesa_copies)
UNION ALL SELECT '2. Receipts', 3, 'change', 'Remove reversed M-Pesa receipts',
       (SELECT -sum(amount) FROM clean_payments WHERE is_reversed)
UNION ALL SELECT '2. Receipts', 4, 'total', 'Valid receipts (money really received)',
       (SELECT sum(amount) FROM payment_matches WHERE status IN ('Matched', 'Review'))
UNION ALL SELECT '2. Receipts', 5, 'change', 'Less paid above the correct invoice amount',
       (SELECT -sum(overpaid) FROM invoice_balances)
UNION ALL SELECT '2. Receipts', 6, 'change', 'Less received but not matched to an invoice',
       (SELECT -sum(amount) FROM payment_review_list)
UNION ALL SELECT '2. Receipts', 7, 'total', 'Receipts that pay for correct sales',
       (SELECT sum(least(received, correct_amount)) FROM invoice_balances)

-- Bridge 3: correct net sales to what the warehouse says left the building
UNION ALL SELECT '3. Warehouse', 1, 'start', 'Correct net sales',
       (SELECT sum(correct_amount) FROM invoice_balances)
UNION ALL SELECT '3. Warehouse', 2, 'change', 'Less year-end invoices not yet delivered',
       (SELECT -sum(correct_amount) FROM invoice_balances WHERE NOT has_delivery)
UNION ALL SELECT '3. Warehouse', 3, 'change', 'Add back goods delivered, then returned, damaged or expired',
       (SELECT sum(amount) FROM clean_credit_notes WHERE reason <> 'Short delivery')
UNION ALL SELECT '3. Warehouse', 4, 'change', 'Add line totals that were billed too low',
       (SELECT sum(kes_value) FROM sales_findings WHERE finding_type = 'Line total too low')
UNION ALL SELECT '3. Warehouse', 5, 'change', 'Add deliveries with no invoice (estimated value)',
       (SELECT sum(kes_value) FROM sales_findings WHERE finding_type = 'Delivery with no invoice')
UNION ALL SELECT '3. Warehouse', 6, 'total', 'Value of goods delivered',
       (SELECT sum((s.unit_price * d.qty_delivered * (100 - s.discount_pct) / 100)::DECIMAL(18,2))
        FROM delivered_lines AS d JOIN clean_sales AS s USING (invoice_no, product_code))
     + (SELECT sum((v.qty_delivered * p.list_price * (100 - c.approved_discount_pct) / 100)::DECIMAL(18,2))
        FROM clean_deliveries AS v
        ASOF JOIN clean_price_list AS p
            ON v.product_code = p.product_code AND v.delivery_date >= p.effective_from
        JOIN clean_distributors AS c ON c.distributor_id = v.distributor_id
        WHERE v.invoice_no IS NULL)

-- Bridge 4: correct net sales to the amount owed
UNION ALL SELECT '4. Amount owed', 1, 'start', 'Correct net sales',
       (SELECT sum(correct_amount) FROM invoice_balances)
UNION ALL SELECT '4. Amount owed', 2, 'change', 'Less valid receipts',
       (SELECT -sum(amount) FROM clean_payments WHERE NOT is_reversed)
UNION ALL SELECT '4. Amount owed', 3, 'change', 'Add back overpayments (they do not reduce what others owe)',
       (SELECT sum(overpaid) FROM invoice_balances)
UNION ALL SELECT '4. Amount owed', 4, 'change', 'Add back the receipt still under review',
       (SELECT sum(amount) FROM payment_review_list)
UNION ALL SELECT '4. Amount owed', 5, 'total', 'Unpaid invoices at 31 December 2025',
       (SELECT sum(unpaid) FROM invoice_balances);

CREATE OR REPLACE TABLE bridges AS
WITH added_up AS (
    SELECT *, sum(CASE WHEN kind = 'total' THEN 0 ELSE kes END)
                  OVER (PARTITION BY bridge ORDER BY step_no) AS running_total
    FROM bridge_steps
)
SELECT *, CASE WHEN kind = 'total' THEN kes - running_total END AS difference
FROM added_up
ORDER BY bridge, step_no;


-- 3. What the unpaid amount is made of ----------------------------------------------------
CREATE OR REPLACE TABLE amount_owed_split AS
SELECT CASE WHEN has_delivery THEN 'Goods delivered' ELSE 'Goods not yet delivered at year-end' END AS goods,
       CASE WHEN due_date < DATE '2025-12-31' THEN 'Overdue' ELSE 'Not yet due' END AS due_status,
       count(*) AS invoices, sum(unpaid) AS kes
FROM invoice_balances
WHERE unpaid > 0
GROUP BY goods, due_status
ORDER BY goods, due_status;

-- 4. By customer. Overpayments are shown beside debt, never netted off.
CREATE OR REPLACE TABLE customer_balances AS
SELECT d.distributor_id, d.distributor_name, d.region,
       sum(b.correct_amount) AS correct_net_sales,
       sum(b.received) AS receipts_matched,
       sum(b.unpaid) AS owes_us,
       sum(b.overpaid) AS we_may_owe,
       coalesce(any_value(r.under_review), 0) AS receipts_under_review
FROM invoice_balances AS b
JOIN clean_distributors AS d USING (distributor_id)
LEFT JOIN (SELECT distributor_id, sum(amount) AS under_review
           FROM payment_review_list GROUP BY distributor_id) AS r USING (distributor_id)
GROUP BY d.distributor_id, d.distributor_name, d.region
ORDER BY owes_us DESC;

-- 5. Five separate measures. They mean different things and must never be added together.
CREATE OR REPLACE TABLE key_figures AS
SELECT 1 AS figure_no, 'Under-billing' AS figure, 'Goods sold for less than they should have been' AS meaning,
       (SELECT sum(kes_value) FROM sales_findings WHERE category = 'Under-billing') AS kes
UNION ALL SELECT 2, 'Possible under-billing', 'Deliveries with no invoice (estimate, to investigate)',
       (SELECT sum(kes_value) FROM sales_findings WHERE category = 'Possible under-billing')
UNION ALL SELECT 3, 'Overstated sales', 'Copied lines, suspected repeats, totals too high and uncredited short deliveries',
       (SELECT sum(kes_value) FROM sales_findings WHERE category = 'Overstated sales')
     + (SELECT sum(line_total::DECIMAL(18,2)) FROM removed_sales_copies)
UNION ALL SELECT 4, 'Overstated receipts', 'Copied and reversed M-Pesa rows',
       (SELECT sum(amount::DECIMAL(18,2)) FROM removed_mpesa_copies)
     + (SELECT sum(amount) FROM clean_payments WHERE is_reversed)
UNION ALL SELECT 5, 'Money that may be owed to customers', 'Paid above the correct invoice amount',
       (SELECT sum(overpaid) FROM invoice_balances)
UNION ALL SELECT 6, 'Unpaid invoices', 'Owed to us at 31 December 2025, due or not yet due',
       (SELECT sum(unpaid) FROM invoice_balances)
ORDER BY figure_no;
