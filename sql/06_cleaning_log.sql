-- Every rule, with rows and KES calculated from the tables, never typed in.
--   kes_effect  = how much the rule changed the table's total
--   kes_flagged = value of records marked for later review, still in the total

CREATE TABLE cleaning_log AS
SELECT 1 AS rule_no, 'clean_sales' AS table_name, 'Removed' AS action,
       'Remove extra copies of identical invoice lines' AS rule,
       '59 were delivered only once. The other is on an invoice not yet delivered' AS reason,
       count(*) AS rows_affected, -sum(line_total::DECIMAL(18,2)) AS kes_effect,
       0::DECIMAL(18,2) AS kes_flagged
FROM removed_sales_copies

UNION ALL
SELECT 2, 'clean_sales', 'Converted', 'Read dates containing / as day/month/year',
       'Deliveries follow 1 to 3 days later only when read this way', count(*), 0, 0
FROM step_sales_numbered WHERE copy_no = 1 AND invoice_date LIKE '%/%'

UNION ALL
SELECT 3, 'clean_sales', 'Filled', 'Calculate a blank quantity from line total, price and discount',
       'The result equals the delivered quantity every time', count(*), 0, 0
FROM clean_sales WHERE qty_source = 'calculated'

UNION ALL
SELECT 4, 'clean_sales', 'Standardised', 'Drop the typed distributor name and use distributor_id',
       'The ID is always valid, but the name is spelled many ways', count(*), 0, 0
FROM step_sales_numbered AS s JOIN raw_distributors AS d USING (distributor_id)
WHERE s.copy_no = 1 AND s.distributor_name <> d.distributor_name

UNION ALL
SELECT 5, 'clean_invoices', 'Flagged', 'Mark invoices that repeat another within 1 day and have no delivery',
       'Strong signs of a duplicate, but a person should confirm (rows are invoices)',
       count(*), 0, sum(invoice_total)
FROM clean_invoices WHERE is_suspected_repeat

UNION ALL
SELECT 6, 'clean_deliveries', 'Flagged', 'Set a blank invoice number to unknown (NULL)',
       'We do not guess which invoice it belongs to', count(*), 0, 0
FROM clean_deliveries WHERE invoice_no IS NULL

UNION ALL
SELECT 7, 'clean_payments', 'Removed', 'Remove extra copies of identical M-Pesa rows',
       'An M-Pesa transaction code belongs to one payment', count(*), -sum(amount::DECIMAL(18,2)), 0
FROM removed_mpesa_copies

UNION ALL
SELECT 8, 'clean_payments', 'Flagged', 'Mark reversed M-Pesa receipts',
       'The money went back. Stage 6 takes them out as a visible step', count(*), 0, sum(amount)
FROM clean_payments WHERE is_reversed

UNION ALL
SELECT 9, 'clean_payments', 'Standardised', 'Link payer name to a distributor, ignoring capitals, spaces and Ltd/Limited',
       'Names differ only in these ways', count(*), 0, 0
FROM clean_payments AS p JOIN clean_distributors AS d USING (distributor_id)
WHERE p.payer_name <> d.distributor_name

UNION ALL
SELECT 10, 'clean_payments', 'Converted', 'Split bank narration into payer name and typed reference',
       'The bank puts both in one column', count(*), 0, 0
FROM step_bank_split

ORDER BY rule_no;


-- Control check: raw + logged changes must equal clean, for rows and for KES.
CREATE TABLE cleaning_control AS
WITH totals AS (
    SELECT 'sales' AS area,
           (SELECT count(*) FROM raw_sales_invoices) AS raw_rows,
           (SELECT count(*) FROM clean_sales) AS clean_rows,
           (SELECT sum(line_total::DECIMAL(18,2)) FROM raw_sales_invoices) AS raw_kes,
           (SELECT sum(line_total) FROM clean_sales) AS clean_kes,
           'clean_sales' AS clean_table
    UNION ALL
    SELECT 'payments',
           (SELECT count(*) FROM raw_mpesa_payments) + (SELECT count(*) FROM raw_bank_payments),
           (SELECT count(*) FROM clean_payments),
           (SELECT sum(amount::DECIMAL(18,2)) FROM raw_mpesa_payments)
             + (SELECT sum(credit_amount::DECIMAL(18,2)) FROM raw_bank_payments),
           (SELECT sum(amount) FROM clean_payments),
           'clean_payments'
),
logged AS (
    SELECT table_name,
           sum(rows_affected) FILTER (WHERE action = 'Removed') AS rows_removed,
           sum(kes_effect) AS kes_effect
    FROM cleaning_log GROUP BY table_name
)
SELECT t.area, t.raw_rows, l.rows_removed, t.clean_rows,
       t.raw_rows - l.rows_removed - t.clean_rows AS row_difference,
       t.raw_kes, l.kes_effect, t.clean_kes,
       t.raw_kes + l.kes_effect - t.clean_kes AS kes_difference
FROM totals AS t JOIN logged AS l ON l.table_name = t.clean_table
ORDER BY t.area DESC;

DROP TABLE step_sales_numbered;
DROP TABLE step_mpesa_numbered;
DROP TABLE step_bank_split;
