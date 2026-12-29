-- 1. Number identical M-Pesa rows: 1 = keep, 2 or more = extra copy.
CREATE TABLE step_mpesa_numbered AS
SELECT *, row_number() OVER (
    PARTITION BY transaction_code, completed_date, payer_name, account_reference, amount, status
) AS copy_no
FROM raw_mpesa_payments;

CREATE TABLE removed_mpesa_copies AS
SELECT * EXCLUDE (copy_no) FROM step_mpesa_numbered WHERE copy_no > 1;

-- 2. Split the bank narration: "<type> <payer name> <reference>". The reference may be missing.
CREATE TABLE step_bank_split AS
WITH without_type AS (
    SELECT *, regexp_replace(narration, '^(RTGS|EFT|CHQ DEP)\s+', '') AS details
    FROM raw_bank_payments
)
SELECT *,
       regexp_extract(details, '\s((?i:inv).*|[0-9]+)$', 1)      AS typed_reference,
       regexp_replace(details, '\s((?i:inv).*|[0-9]+)$', '')     AS payer_name
FROM without_type;

-- 3. Put both channels in one table with the same columns.
-- typed_reference stays exactly as typed. Stage 5 will interpret it.
CREATE TABLE clean_payments AS
WITH both_channels AS (
    SELECT 'M-Pesa' AS channel, transaction_code AS payment_id, completed_date::DATE AS payment_date,
           payer_name, account_reference AS typed_reference,
           amount::DECIMAL(18,2) AS amount, status = 'Reversed' AS is_reversed
    FROM step_mpesa_numbered WHERE copy_no = 1
    UNION ALL
    SELECT 'Bank', bank_reference, value_date::DATE,
           payer_name, typed_reference, credit_amount::DECIMAL(18,2), false
    FROM step_bank_split
)
SELECT p.channel, p.payment_id, p.payment_date, d.distributor_id, p.payer_name,
       nullif(p.typed_reference, '') AS typed_reference, p.amount, p.is_reversed
FROM both_channels AS p
LEFT JOIN clean_distributors AS d
  ON standard_name(p.payer_name) = standard_name(d.distributor_name);
