-- Lists the problems found in the raw data. Nothing is fixed here.
--
-- Each check returns rows_affected and kes_value.
-- kes_value is the value of the affected records. It is NOT a loss, and the
-- values must not be added together because one record can fail several checks.


-- 1. Helper views ------------------------------------------------------------

-- Invoice lines with real dates and numbers. try_cast gives NULL if a value is not valid.
CREATE VIEW p_lines AS
SELECT
    *,
    CASE WHEN invoice_date LIKE '%/%'
         THEN try_strptime(invoice_date, '%d/%m/%Y')
         ELSE try_strptime(invoice_date, '%Y-%m-%d')
    END::DATE                            AS invoice_day,
    try_cast(line_total AS DECIMAL(18,2)) AS line_kes
FROM raw_sales_invoices;

-- Number the copies of each identical row: the first is 1, extra copies are 2, 3...
CREATE VIEW p_lines_numbered AS
SELECT *, row_number() OVER (
    PARTITION BY invoice_no, invoice_date, distributor_id, distributor_name, sales_rep,
                 product_code, qty_cases, unit_price, discount_pct, line_total
) AS copy_no
FROM p_lines;

-- One row per invoice, ignoring extra copies. "basket" is its products and values as one text.
CREATE VIEW p_invoices AS
SELECT
    invoice_no,
    distributor_id,
    invoice_day,
    sum(line_kes) AS invoice_kes,
    string_agg(product_code || ':' || line_total, ', ' ORDER BY product_code) AS basket
FROM p_lines_numbered
WHERE copy_no = 1
GROUP BY invoice_no, distributor_id, invoice_day;

-- Invoices that repeat another invoice's customer and basket under a new number.
CREATE VIEW p_repeat_invoices AS
SELECT
    later.invoice_no,
    earlier.invoice_no                       AS repeats_invoice_no,
    later.distributor_id,
    later.invoice_kes,
    later.invoice_day - earlier.invoice_day  AS days_apart,
    later.invoice_no IN (SELECT invoice_no FROM raw_deliveries) AS has_delivery
FROM p_invoices AS later
JOIN p_invoices AS earlier
  ON  later.distributor_id = earlier.distributor_id
  AND later.basket         = earlier.basket
  AND later.invoice_no     > earlier.invoice_no;

-- M-Pesa rows with copies numbered and the typed reference put into a group.
CREATE VIEW p_mpesa AS
SELECT
    *,
    try_cast(amount AS DECIMAL(18,2)) AS kes,
    row_number() OVER (PARTITION BY transaction_code, completed_date, payer_name,
                                    account_reference, amount, status) AS copy_no,
    CASE WHEN account_reference = '' THEN 'missing'
         WHEN account_reference IN (SELECT invoice_no FROM raw_sales_invoices) THEN 'exact'
         ELSE 'mistyped'
    END AS reference_quality
FROM raw_mpesa_payments;

-- Bank narration looks like: "RTGS <payer name> <invoice number>".
CREATE VIEW p_bank AS
SELECT
    *,
    try_cast(credit_amount AS DECIMAL(18,2)) AS kes,
    regexp_extract(narration, 'INV-2025-[0-9]{5}$') AS invoice_no,
    CASE WHEN NOT regexp_matches(narration, '[0-9]') THEN 'missing'
         WHEN regexp_extract(narration, 'INV-2025-[0-9]{5}$')
              IN (SELECT invoice_no FROM raw_sales_invoices) THEN 'exact'
         ELSE 'mistyped'
    END AS reference_quality
FROM raw_bank_payments;

-- Completed receipts with an exact invoice number. receipt_order > 1 means an earlier
-- receipt already had the same invoice and amount.
CREATE VIEW p_repeat_receipts AS
WITH receipts AS (
    SELECT transaction_code AS receipt_no, account_reference AS invoice_no, kes,
           completed_date::DATE AS paid_on
    FROM p_mpesa
    WHERE copy_no = 1 AND status = 'Completed' AND reference_quality = 'exact'
    UNION ALL
    SELECT bank_reference, invoice_no, kes, value_date::DATE
    FROM p_bank
    WHERE reference_quality = 'exact'
)
SELECT *, row_number() OVER (PARTITION BY invoice_no, kes ORDER BY paid_on, receipt_no) AS receipt_order
FROM receipts;


-- 2. The checks ---------------------------------------------------------------
-- kind: Error            = the evidence shows the record is wrong or incomplete
--       Investigate      = unusual, but there may be a good explanation
--       Format           = the same thing is written in different ways
--       Expected clear   = a check we hoped would find nothing

CREATE TABLE profile_problems AS

-- Sales
SELECT 1 AS check_no, 'sales_invoices' AS table_name, 'Error' AS kind,
       'Invoice line appears more than once, identical in every column' AS problem,
       count(*) AS rows_affected, sum(line_kes) AS kes_value
FROM p_lines_numbered WHERE copy_no > 1

UNION ALL
SELECT 2, 'sales_invoices', 'Investigate',
       'Whole invoice repeated under a new number within 1 day, with no delivery (count is invoices)',
       count(*), sum(invoice_kes)
FROM p_repeat_invoices WHERE days_apart <= 1 AND NOT has_delivery

UNION ALL
SELECT 3, 'sales_invoices', 'Error', 'Quantity is blank', count(*), sum(line_kes)
FROM p_lines WHERE qty_cases = ''

UNION ALL
SELECT 4, 'sales_invoices', 'Format', 'Date written as day/month/year instead of year-month-day',
       count(*), NULL
FROM p_lines WHERE invoice_date LIKE '%/%'

UNION ALL
SELECT 5, 'sales_invoices', 'Format', 'Distributor name differs from the distributors file',
       count(*), NULL
FROM p_lines AS s JOIN raw_distributors AS d USING (distributor_id)
WHERE s.distributor_name <> d.distributor_name

-- Deliveries
UNION ALL
SELECT 6, 'deliveries', 'Error', 'Invoice number is blank', count(*), NULL
FROM raw_deliveries WHERE invoice_no = ''

UNION ALL
SELECT 7, 'sales_invoices', 'Investigate',
       'Invoice has no delivery, excluding check 2 (count is invoices)', count(*), sum(invoice_kes)
FROM p_invoices
WHERE invoice_no NOT IN (SELECT invoice_no FROM raw_deliveries)
  AND invoice_no NOT IN (SELECT invoice_no FROM p_repeat_invoices WHERE days_apart <= 1 AND NOT has_delivery)

-- M-Pesa
UNION ALL
SELECT 8, 'mpesa_payments', 'Error', 'Receipt appears more than once, identical in every column',
       count(*), sum(kes)
FROM p_mpesa WHERE copy_no > 1

UNION ALL
SELECT 9, 'mpesa_payments', 'Error', 'Receipt was reversed, so the money was not kept',
       count(*), sum(kes)
FROM p_mpesa WHERE status = 'Reversed' AND copy_no = 1

UNION ALL
SELECT 10, 'mpesa_payments', 'Error', 'Account reference is blank', count(*), sum(kes)
FROM p_mpesa WHERE reference_quality = 'missing' AND copy_no = 1

UNION ALL
SELECT 11, 'mpesa_payments', 'Format', 'Account reference is not an exact invoice number', count(*), sum(kes)
FROM p_mpesa WHERE reference_quality = 'mistyped' AND copy_no = 1

UNION ALL
SELECT 12, 'mpesa_payments', 'Format', 'Payer name differs from the distributors file', count(*), NULL
FROM p_mpesa WHERE copy_no = 1 AND payer_name NOT IN (SELECT distributor_name FROM raw_distributors)

-- Bank
UNION ALL
SELECT 13, 'bank_payments', 'Error', 'Narration has no invoice number', count(*), sum(kes)
FROM p_bank WHERE reference_quality = 'missing'

UNION ALL
SELECT 14, 'bank_payments', 'Format', 'Narration has an invoice number that is not exact', count(*), sum(kes)
FROM p_bank WHERE reference_quality = 'mistyped'

UNION ALL
SELECT 15, 'bank_payments', 'Format', 'Payer name in narration differs from the distributors file',
       count(*), NULL
FROM p_bank AS b
WHERE NOT EXISTS (SELECT 1 FROM raw_distributors AS d
                  WHERE regexp_replace(b.narration, '^(RTGS|EFT|CHQ DEP) ', '') = d.distributor_name
                     OR starts_with(regexp_replace(b.narration, '^(RTGS|EFT|CHQ DEP) ', ''), d.distributor_name || ' '))

UNION ALL
SELECT 16, 'mpesa + bank', 'Investigate',
       'Second receipt for the same invoice and amount, with a different code', count(*), sum(kes)
FROM p_repeat_receipts WHERE receipt_order > 1

-- Checks we hope are clear
UNION ALL
SELECT 17, 'sales_invoices', 'Expected clear', 'Date, price, discount or total cannot be read', count(*), NULL
FROM p_lines
WHERE invoice_day IS NULL OR line_kes IS NULL
   OR try_cast(unit_price AS DECIMAL(18,2)) IS NULL OR try_cast(discount_pct AS DECIMAL(9,4)) IS NULL

UNION ALL
SELECT 18, 'all payments', 'Expected clear', 'Amount cannot be read, or is zero or negative', count(*), NULL
FROM (SELECT kes FROM p_mpesa UNION ALL SELECT kes FROM p_bank) WHERE kes IS NULL OR kes <= 0

UNION ALL
SELECT 19, 'sales_invoices', 'Expected clear', 'Distributor or product code does not exist', count(*), NULL
FROM p_lines
WHERE distributor_id NOT IN (SELECT distributor_id FROM raw_distributors)
   OR product_code NOT IN (SELECT product_code FROM raw_products)

UNION ALL
SELECT 20, 'deliveries', 'Expected clear', 'Filled-in invoice number does not exist in sales', count(*), NULL
FROM raw_deliveries
WHERE invoice_no <> '' AND invoice_no NOT IN (SELECT invoice_no FROM raw_sales_invoices)

UNION ALL
SELECT 21, 'credit_notes', 'Expected clear', 'Invoice number does not exist in sales', count(*), NULL
FROM raw_credit_notes WHERE invoice_no NOT IN (SELECT invoice_no FROM raw_sales_invoices)

UNION ALL
SELECT 22, 'sales_invoices', 'Expected clear', 'One invoice has two dates or two customers', count(*), NULL
FROM (SELECT invoice_no FROM p_lines GROUP BY invoice_no
      HAVING count(DISTINCT invoice_date) > 1 OR count(DISTINCT distributor_id) > 1)

ORDER BY check_no;


-- 3. Evidence for the judgement calls ------------------------------------------

CREATE TABLE profile_evidence AS

-- Check 1: did the warehouse deliver the quantity once or twice?
SELECT 1 AS check_no, 'Copied lines where the warehouse delivered the quantity only once' AS evidence,
       count(*)::VARCHAR AS result
FROM p_lines_numbered AS s
JOIN (SELECT invoice_no, product_code, sum(qty_delivered::INT) AS delivered
      FROM raw_deliveries GROUP BY ALL) AS d USING (invoice_no, product_code)
WHERE s.copy_no > 1 AND d.delivered <= s.qty_cases::INT

UNION ALL
SELECT 2, 'Pairs with same customer and basket: days apart, later one delivered?, pairs',
       string_agg(days_apart || ' days, ' || has_delivery || ', ' || pairs, '; ' ORDER BY days_apart)
FROM (SELECT days_apart, has_delivery, count(*) AS pairs FROM p_repeat_invoices GROUP BY ALL)

UNION ALL
SELECT 2, 'Exact receipts naming the 18 repeat invoices', count(*)::VARCHAR
FROM (SELECT account_reference AS invoice_no FROM raw_mpesa_payments UNION ALL SELECT invoice_no FROM p_bank)
WHERE invoice_no IN (SELECT invoice_no FROM p_repeat_invoices WHERE days_apart <= 1 AND NOT has_delivery)

UNION ALL
SELECT 3, 'Blank quantities where line total / net price equals the delivered quantity', count(*)::VARCHAR
FROM p_lines AS s JOIN raw_deliveries AS d USING (invoice_no, product_code)
WHERE s.qty_cases = ''
  AND abs(s.line_kes / (s.unit_price::DOUBLE * (1 - s.discount_pct::DOUBLE / 100)) - d.qty_delivered::INT) < 0.01

UNION ALL
SELECT 4, 'Slash dates run from / to, read as day/month', min(invoice_day) || ' to ' || max(invoice_day)
FROM p_lines WHERE invoice_date LIKE '%/%'

UNION ALL
SELECT 4, 'Slash dates that would also be valid as month/day', count(*)::VARCHAR
FROM p_lines WHERE invoice_date LIKE '%/%' AND try_strptime(invoice_date, '%m/%d/%Y') IS NOT NULL

UNION ALL
SELECT 4, 'Days from slash-dated invoice to delivery, read as day/month',
       min(d.delivery_date::DATE - s.invoice_day) || ' to ' || max(d.delivery_date::DATE - s.invoice_day)
FROM p_lines AS s JOIN raw_deliveries AS d USING (invoice_no, product_code)
WHERE s.invoice_date LIKE '%/%'

UNION ALL
SELECT 4, 'Same, read as month/day (valid dates only)',
       min(d.delivery_date::DATE - try_strptime(s.invoice_date, '%m/%d/%Y')::DATE) || ' to ' ||
       max(d.delivery_date::DATE - try_strptime(s.invoice_date, '%m/%d/%Y')::DATE)
FROM p_lines AS s JOIN raw_deliveries AS d USING (invoice_no, product_code)
WHERE s.invoice_date LIKE '%/%'

UNION ALL
SELECT 5, 'Different spellings in sales, for 40 distributors', count(DISTINCT distributor_name)::VARCHAR
FROM raw_sales_invoices

UNION ALL
SELECT 7, 'Dates of invoices with no delivery, excluding check 2', min(invoice_day) || ' to ' || max(invoice_day)
FROM p_invoices
WHERE invoice_no NOT IN (SELECT invoice_no FROM raw_deliveries)
  AND invoice_no NOT IN (SELECT invoice_no FROM p_repeat_invoices WHERE days_apart <= 1 AND NOT has_delivery)

UNION ALL
SELECT 11, 'Examples of mistyped references',
       string_agg(example, ', ' ORDER BY example)
FROM (SELECT min(account_reference) AS example FROM p_mpesa WHERE reference_quality = 'mistyped'
      GROUP BY regexp_replace(account_reference, '[0-9]', '9', 'g'))

UNION ALL
SELECT 1, 'Copied lines on invoices with no delivery yet, so the warehouse cannot confirm', count(*)::VARCHAR
FROM p_lines_numbered
WHERE copy_no > 1 AND invoice_no NOT IN (SELECT invoice_no FROM raw_deliveries WHERE invoice_no <> '')

UNION ALL
SELECT 16, 'Of those invoices, how many received more than the invoice total (before credit notes)', count(*)::VARCHAR
FROM p_invoices AS i
JOIN (SELECT invoice_no, sum(kes) AS received, max(receipt_order) AS most_repeats
      FROM p_repeat_receipts GROUP BY invoice_no) AS r USING (invoice_no)
WHERE r.most_repeats > 1 AND r.received > i.invoice_kes + 1

ORDER BY check_no, evidence;
