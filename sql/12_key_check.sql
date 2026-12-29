-- Compares our results with the answer key, record by record.
-- TEMP tables vanish when the script ends, so the key is never saved in our database.
-- key_errors is loaded by src/compare_with_key.py.

-- Our findings, written with the same type names and reference style as the key.
CREATE TEMP TABLE our_findings AS

SELECT CASE exception_type
           WHEN 'Copied invoice line'         THEN 'Exact duplicate row in sales export'
           WHEN 'Short delivery not credited' THEN 'Short delivery, no credit note'
           WHEN 'Old price used'              THEN 'Old price used'
           WHEN 'Discount above approved'     THEN 'Discount above approved rate'
           ELSE 'Line total arithmetic error'
       END AS error_type,
       -- The evidence text starts with the product code.
       reference || '/' || left(evidence, 4) AS reference,
       -- The key shows line totals that were too high as negative.
       CASE WHEN exception_type = 'Line total too high' THEN -kes_value ELSE kes_value END AS kes
FROM exceptions
WHERE exception_type IN ('Copied invoice line', 'Short delivery not credited', 'Old price used',
                         'Discount above approved', 'Line total too high', 'Line total too low')

UNION ALL
SELECT 'Invoice entered twice under a new number',
       invoice_no || ' (copy of ' || repeats_invoice_no || ')', invoice_total
FROM clean_invoices WHERE is_suspected_repeat

UNION ALL
SELECT CASE exception_type
           WHEN 'Delivery with no invoice'       THEN 'Delivered but never invoiced'
           WHEN 'Copied M-Pesa row'              THEN 'Same M-Pesa transaction exported twice'
           WHEN 'Unexplained short payment'      THEN 'Unexplained underpayment'
           WHEN 'Old invoice, nothing received'  THEN 'Old invoice never paid'
       END, reference, kes_value
FROM exceptions
WHERE exception_type IN ('Delivery with no invoice', 'Copied M-Pesa row',
                         'Unexplained short payment', 'Old invoice, nothing received')

UNION ALL
SELECT 'Reversed M-Pesa payment', clean_reference(typed_reference) || ' (' || payment_id || ')', amount
FROM clean_payments WHERE is_reversed

UNION ALL
-- The second payment of the same amount on an overpaid invoice.
SELECT 'Customer paid twice', invoice_no || ' (' || payment_id || ')', amount
FROM (SELECT *, row_number() OVER (PARTITION BY invoice_no, amount ORDER BY payment_date, payment_id) AS n
      FROM payment_matches WHERE status = 'Matched')
WHERE n = 2 AND invoice_no IN (SELECT reference FROM exceptions WHERE exception_type = 'Suspected double payment')

UNION ALL
SELECT 'Badly typed payment reference', invoice_no || ' (' || payment_id || ')', 0
FROM payment_matches WHERE method = '2. Cleaned reference'

UNION ALL
SELECT 'Missing payment reference', invoice_no || ' (' || payment_id || ')', 0
FROM payment_matches WHERE typed_reference IS NULL AND status = 'Matched'

UNION ALL
SELECT 'Missing quantity', invoice_no || '/' || product_code, 0
FROM clean_sales WHERE qty_source = 'calculated';


-- FULL JOIN keeps records that are on only one side: missed by us, or flagged only by us.
CREATE TEMP TABLE key_comparison AS
SELECT coalesce(k.error_type, o.error_type) AS error_type,
       k.reference AS key_reference, o.reference AS our_reference,
       k.kes AS key_kes, o.kes AS our_kes
FROM key_errors AS k
FULL JOIN our_findings AS o ON o.error_type = k.error_type AND o.reference = k.reference;

CREATE TEMP TABLE key_summary AS
SELECT error_type,
       count(key_reference) AS in_key,
       count(*) FILTER (WHERE key_reference IS NOT NULL AND our_reference IS NOT NULL) AS found,
       count(*) FILTER (WHERE our_reference IS NULL) AS missed,
       count(*) FILTER (WHERE key_reference IS NULL) AS flagged_wrongly,
       coalesce(sum(key_kes), 0) AS key_kes,
       coalesce(sum(our_kes), 0) AS our_kes,
       coalesce(sum(our_kes), 0) - coalesce(sum(key_kes), 0) AS kes_difference
FROM key_comparison
GROUP BY error_type
ORDER BY error_type;
