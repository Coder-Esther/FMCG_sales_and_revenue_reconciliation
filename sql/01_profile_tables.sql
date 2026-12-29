-- One line per table: how many rows, and does the expected key identify each row once?
-- key_repeats = 0 means the key is unique.

CREATE TABLE profile_tables AS
WITH keys AS (
    SELECT 'products' AS table_name, 'product_code' AS expected_key, product_code AS key_value FROM raw_products
    UNION ALL
    SELECT 'price_list', 'product_code + effective_from', concat_ws('|', product_code, effective_from) FROM raw_price_list
    UNION ALL
    SELECT 'distributors', 'distributor_id', distributor_id FROM raw_distributors
    UNION ALL
    SELECT 'sales_invoices', 'invoice_no + product_code', concat_ws('|', invoice_no, product_code) FROM raw_sales_invoices
    UNION ALL
    SELECT 'deliveries', 'delivery_note_no + product_code', concat_ws('|', delivery_note_no, product_code) FROM raw_deliveries
    UNION ALL
    SELECT 'credit_notes', 'credit_note_no', credit_note_no FROM raw_credit_notes
    UNION ALL
    SELECT 'mpesa_payments', 'transaction_code', transaction_code FROM raw_mpesa_payments
    UNION ALL
    SELECT 'bank_payments', 'bank_reference', bank_reference FROM raw_bank_payments
    UNION ALL
    SELECT 'monthly_targets', 'month + distributor_id', concat_ws('|', month, distributor_id) FROM raw_monthly_targets
)
SELECT
    table_name,
    expected_key,
    count(*)                             AS row_count,
    count(DISTINCT key_value)            AS distinct_keys,
    count(*) - count(DISTINCT key_value) AS key_repeats
FROM keys
GROUP BY table_name, expected_key
ORDER BY row_count DESC;
