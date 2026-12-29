-- Matches each receipt to an invoice in three steps, strongest evidence first.
-- A receipt matched in one step is not looked at again in the next.
-- Anything uncertain goes to the review list. Nothing is forced.


-- Preparation -----------------------------------------------------------------

-- What each invoice should bring in: invoice, less credit notes, less goods
-- billed but not delivered and not yet credited (found in stage 4).
CREATE OR REPLACE TABLE invoice_due AS
WITH credits AS (
    SELECT invoice_no, sum(amount) AS credited
    FROM clean_credit_notes GROUP BY invoice_no
),
shorts AS (
    SELECT reference AS invoice_no, sum(kes_value) AS short_value
    FROM sales_findings WHERE finding_type = 'Short delivery not credited'
    GROUP BY reference
)
SELECT i.invoice_no, i.distributor_id, i.invoice_date, i.is_suspected_repeat, i.invoice_total,
       coalesce(c.credited, 0)    AS credited,
       coalesce(s.short_value, 0) AS short_value,
       i.invoice_total - coalesce(c.credited, 0) - coalesce(s.short_value, 0) AS amount_due
FROM clean_invoices AS i
LEFT JOIN credits AS c USING (invoice_no)
LEFT JOIN shorts  AS s USING (invoice_no);

-- Turn a typed reference into an invoice number:
--   1. capitals, and letter O becomes zero    INV-2025-O0460 -> INV-2025-00460
--   2. keep only the digits                   202500460
--   3. keep the last five, padded with zeros  00460   ('457' -> '00457')
-- Only 3 to 5 digits, or 2025 followed by 5 digits, are accepted. Anything else gives NULL.
CREATE OR REPLACE MACRO digits_only(reference) AS
    regexp_replace(replace(upper(reference), 'O', '0'), '[^0-9]', '', 'g');
CREATE OR REPLACE MACRO clean_reference(reference) AS
    CASE WHEN regexp_matches(digits_only(reference), '^(2025[0-9]{5}|[0-9]{3,5})$')
         THEN 'INV-2025-' || lpad(right(digits_only(reference), 5), 5, '0')
    END;


-- Step 1: exact reference -------------------------------------------------------
-- The customer must also agree, and the payment cannot be before the invoice.
CREATE OR REPLACE TABLE match_step_1 AS
SELECT p.payment_id, i.invoice_no, p.amount
FROM clean_payments AS p
JOIN invoice_due AS i
  ON  i.invoice_no     = p.typed_reference
  AND i.distributor_id = p.distributor_id
  AND i.invoice_date  <= p.payment_date
WHERE NOT p.is_reversed;


-- Step 2: cleaned reference -------------------------------------------------------
-- Extra test: the amount must fit what is still unpaid after step 1.
CREATE OR REPLACE TABLE match_step_2 AS
WITH paid AS (
    SELECT invoice_no, sum(amount) AS paid FROM match_step_1 GROUP BY invoice_no
),
candidates AS (
    SELECT p.payment_id, i.invoice_no, p.amount,
           i.amount_due - coalesce(paid.paid, 0) AS unpaid,
           sum(p.amount) OVER (PARTITION BY i.invoice_no) AS claimed
    FROM clean_payments AS p
    JOIN invoice_due AS i
      ON  i.invoice_no     = clean_reference(p.typed_reference)
      AND i.distributor_id = p.distributor_id
      AND i.invoice_date  <= p.payment_date
    LEFT JOIN paid ON paid.invoice_no = i.invoice_no
    WHERE NOT p.is_reversed
      AND p.payment_id NOT IN (SELECT payment_id FROM match_step_1)
)
SELECT payment_id, invoice_no, amount
FROM candidates
WHERE claimed <= unpaid + 1;


-- Step 3: no usable reference -------------------------------------------------------
-- Same customer, 1 to 120 days after the invoice, and an amount that makes sense.
-- (In step 1 every payment arrived 10 to 95 days after its invoice.)
CREATE OR REPLACE TABLE step_3_candidates AS
WITH paid AS (
    SELECT invoice_no, sum(amount) AS paid
    FROM (SELECT * FROM match_step_1 UNION ALL SELECT * FROM match_step_2)
    GROUP BY invoice_no
),
possible AS (
    SELECT p.payment_id, p.amount, i.invoice_no, i.amount_due,
           i.amount_due - coalesce(paid.paid, 0) AS unpaid
    FROM clean_payments AS p
    JOIN invoice_due AS i
      ON  i.distributor_id = p.distributor_id
      AND p.payment_date - i.invoice_date BETWEEN 1 AND 120
    LEFT JOIN paid ON paid.invoice_no = i.invoice_no
    WHERE NOT p.is_reversed
      AND NOT i.is_suspected_repeat
      AND p.payment_id NOT IN (SELECT payment_id FROM match_step_1)
      AND p.payment_id NOT IN (SELECT payment_id FROM match_step_2)
),
labelled AS (
    SELECT *,
        CASE WHEN abs(amount - unpaid) <= 1 THEN 'pays the unpaid balance exactly'
             -- Part payments in this data are 60% or 40% of the amount due.
             WHEN abs(unpaid - amount_due) <= 1
              AND (abs(amount - amount_due * 0.6) <= 1 OR abs(amount - amount_due * 0.4) <= 1)
                  THEN 'could be a part payment (60% or 40%)'
             WHEN abs(amount - amount_due) <= 1 THEN 'equals an invoice that already has a payment'
        END AS fit
    FROM possible
)
SELECT *,
       count(*) FILTER (WHERE fit = 'pays the unpaid balance exactly')
           OVER (PARTITION BY payment_id) AS exact_fits_for_payment,
       count(*) FILTER (WHERE fit = 'pays the unpaid balance exactly')
           OVER (PARTITION BY invoice_no) AS exact_fits_for_invoice
FROM labelled
WHERE fit IS NOT NULL;

-- Accept only when one payment fits one invoice and neither has another exact fit.
CREATE OR REPLACE TABLE match_step_3 AS
SELECT payment_id, invoice_no, amount
FROM step_3_candidates
WHERE fit = 'pays the unpaid balance exactly'
  AND exact_fits_for_payment = 1
  AND exact_fits_for_invoice = 1;


-- Result: one row for every receipt ---------------------------------------------------
CREATE OR REPLACE TABLE payment_matches AS
WITH matched AS (
    SELECT payment_id, invoice_no, '1. Exact reference' AS method, 'High' AS confidence FROM match_step_1
    UNION ALL
    SELECT payment_id, invoice_no, '2. Cleaned reference', 'High' FROM match_step_2
    UNION ALL
    SELECT payment_id, invoice_no, '3. Payer, amount and date', 'Medium' FROM match_step_3
)
SELECT p.payment_id, p.channel, p.payment_date, p.distributor_id, p.typed_reference, p.amount,
       CASE WHEN p.is_reversed THEN 'Reversed'
            WHEN m.invoice_no IS NOT NULL THEN 'Matched'
            ELSE 'Review' END AS status,
       m.invoice_no,
       coalesce(m.method, 'Not matched') AS method,
       coalesce(m.confidence, 'None')    AS confidence
FROM clean_payments AS p
LEFT JOIN matched AS m USING (payment_id);

-- Review list: what a person needs in order to decide.
CREATE OR REPLACE TABLE payment_review_list AS
WITH suggestions AS (
    SELECT payment_id, count(*) AS possible_invoices,
           string_agg(invoice_no || ' ' || fit, '; ' ORDER BY invoice_no) AS suggestion
    FROM step_3_candidates
    GROUP BY payment_id
)
SELECT m.payment_id, m.channel, m.payment_date, m.distributor_id, d.distributor_name,
       m.typed_reference, m.amount,
       coalesce(s.possible_invoices, 0) AS possible_invoices,
       CASE WHEN s.suggestion IS NOT NULL THEN s.suggestion
            WHEN m.typed_reference IS NULL THEN 'No invoice fits this customer, amount and date'
            ELSE 'Reference suggests ' || coalesce(clean_reference(m.typed_reference), 'no invoice')
                 || ', but the customer, date or amount does not fit'
       END AS reason
FROM payment_matches AS m
JOIN clean_distributors AS d USING (distributor_id)
LEFT JOIN suggestions AS s USING (payment_id)
WHERE m.status = 'Review'
ORDER BY m.amount DESC;

CREATE OR REPLACE TABLE payment_match_summary AS
SELECT status, method, confidence, count(*) AS receipts, sum(amount) AS kes_value
FROM payment_matches
GROUP BY status, method, confidence
ORDER BY status, method;

-- Invoices that received more than was due. Late or part payments are not listed.
CREATE OR REPLACE TABLE overpaid_invoices AS
SELECT i.invoice_no, i.distributor_id, i.amount_due, count(*) AS receipts,
       sum(m.amount) AS received, sum(m.amount) - i.amount_due AS overpaid,
       count(*) - count(DISTINCT m.amount) AS repeated_amounts
FROM payment_matches AS m
JOIN invoice_due AS i USING (invoice_no)
WHERE m.status = 'Matched'
GROUP BY i.invoice_no, i.distributor_id, i.amount_due
HAVING sum(m.amount) > i.amount_due + 1
ORDER BY overpaid DESC;


-- How reliable is step 3? ----------------------------------------------------------------
-- Take receipts whose exact invoice is known, hide the reference one at a time, and see
-- whether customer + date + unpaid balance would have found the same invoice.
CREATE OR REPLACE TABLE step_3_backtest AS
WITH paid AS (
    SELECT invoice_no, sum(amount) AS paid
    FROM payment_matches WHERE status = 'Matched' GROUP BY invoice_no
),
fits AS (
    SELECT m.payment_id, m.invoice_no AS true_invoice, i.invoice_no AS found_invoice
    FROM payment_matches AS m
    LEFT JOIN invoice_due AS i
      ON  i.distributor_id = m.distributor_id
      AND m.payment_date - i.invoice_date BETWEEN 1 AND 120
      AND NOT i.is_suspected_repeat
      -- unpaid balance as it would be without this receipt
      AND abs(m.amount - (i.amount_due
              - coalesce((SELECT paid FROM paid WHERE paid.invoice_no = i.invoice_no), 0)
              + CASE WHEN i.invoice_no = m.invoice_no THEN m.amount ELSE 0 END)) <= 1
    WHERE m.method = '1. Exact reference'
),
per_payment AS (
    SELECT payment_id, count(found_invoice) AS invoices_found,
           bool_or(found_invoice = true_invoice) AS includes_true_invoice
    FROM fits GROUP BY payment_id
)
SELECT CASE WHEN invoices_found = 0 THEN 'No match, sent to review'
            WHEN invoices_found > 1 THEN 'Several matches, sent to review'
            WHEN includes_true_invoice THEN 'Matched to the right invoice'
            ELSE 'Matched to the WRONG invoice' END AS outcome,
       count(*) AS receipts
FROM per_payment
GROUP BY outcome
ORDER BY receipts DESC;
