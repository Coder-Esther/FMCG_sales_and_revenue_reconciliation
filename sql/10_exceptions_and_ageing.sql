-- 1. What to do about each type of exception ------------------------------------------
-- strength: Strong  = the records themselves show the problem
--           Likely  = good evidence, but a person should confirm
--           Unclear = there could be an ordinary explanation
CREATE OR REPLACE TABLE exception_actions (exception_type VARCHAR, strength VARCHAR, suggested_action VARCHAR);
INSERT INTO exception_actions VALUES
('Copied invoice line',          'Strong',  'Remove the copy from the sales report and find out how it was loaded twice'),
('Suspected repeat invoice',     'Likely',  'Ask the sales rep and customer whether there was a second order. If not, cancel the invoice'),
('Line total too high',          'Strong',  'Correct the invoice and credit the customer'),
('Short delivery not credited',  'Strong',  'Check the signed delivery note, then issue a credit note'),
('Old price used',               'Strong',  'Check whether the old price was agreed. If not, update the price in the system'),
('Discount above approved',      'Strong',  'Ask who approved the discount and record the approval'),
('Line total too low',           'Strong',  'Correct the invoice and decide whether to bill the difference'),
('Delivery with no invoice',     'Likely',  'Find the signed delivery note and invoice the customer if the goods were received'),
('Copied M-Pesa row',            'Strong',  'Remove the copy and check how the statement was imported'),
('Reversed M-Pesa receipt',      'Strong',  'Do not count as paid. Confirm whether the customer has paid again'),
('Suspected double payment',     'Likely',  'Confirm with the customer, then refund or use against another invoice'),
('Customer paid an overcharge',  'Strong',  'Refund the difference or use it against another invoice'),
('Payment not matched',          'Unclear', 'Ask the customer which invoice this pays'),
('Unexplained short payment',    'Unclear', 'Ask the customer why less was paid. There may be a dispute we have not recorded'),
('Old invoice, nothing received', 'Strong', 'Contact the customer, confirm they received the goods and agree a payment date'),
('Invoiced at year-end, not yet delivered', 'Unclear', 'Confirm the goods were delivered in January and decide which year the sale belongs to');


-- 2. The exceptions table ------------------------------------------------------------------
-- One row per exception. The same invoice can appear under two categories when one mistake
-- affects two figures (an overcharge overstates sales AND leaves us owing the customer).
CREATE OR REPLACE TABLE exceptions AS
WITH found AS (
    SELECT finding_type AS exception_type, category, reference, distributor_id, sales_rep,
           finding_date AS exception_date, kes_value,
           concat_ws(': ', product_code, evidence) AS evidence
    FROM sales_findings

    UNION ALL
    SELECT 'Copied invoice line', 'Overstated sales', r.invoice_no, r.distributor_id, r.sales_rep,
           i.invoice_date, r.line_total::DECIMAL(18,2),
           r.product_code || ': same line appears twice, identical in every column'
    FROM removed_sales_copies AS r JOIN clean_invoices AS i USING (invoice_no)

    UNION ALL
    SELECT 'Copied M-Pesa row', 'Overstated receipts', r.transaction_code, p.distributor_id, d.sales_rep,
           p.payment_date, r.amount::DECIMAL(18,2),
           'Transaction code appears twice, identical in every column'
    FROM removed_mpesa_copies AS r
    JOIN clean_payments AS p ON p.payment_id = r.transaction_code
    JOIN clean_distributors AS d USING (distributor_id)

    UNION ALL
    SELECT 'Reversed M-Pesa receipt', 'Overstated receipts', p.payment_id, p.distributor_id, d.sales_rep,
           p.payment_date, p.amount,
           'Status is Reversed. Reference typed: ' || coalesce(p.typed_reference, 'none')
               || '. Still unpaid on that invoice: ' || coalesce(b.unpaid::VARCHAR, 'not known')
    FROM clean_payments AS p
    JOIN clean_distributors AS d USING (distributor_id)
    LEFT JOIN invoice_balances AS b ON b.invoice_no = clean_reference(p.typed_reference)
    WHERE p.is_reversed

    UNION ALL
    -- Overpaid invoices: a repeated payment, or a wrong total that the customer paid in full.
    SELECT CASE WHEN o.repeated_amounts > 0 THEN 'Suspected double payment'
                ELSE 'Customer paid an overcharge' END,
           'Money that may be owed to customers', b.invoice_no, b.distributor_id, b.sales_rep,
           pay.last_payment, b.overpaid,
           'Correct amount ' || b.correct_amount || ', received ' || b.received || ' (' || pay.payments || ')'
    FROM invoice_balances AS b
    LEFT JOIN overpaid_invoices AS o USING (invoice_no)
    JOIN (SELECT invoice_no, max(payment_date) AS last_payment,
                 string_agg(payment_id || ' ' || amount, ', ' ORDER BY payment_date, payment_id) AS payments
          FROM payment_matches WHERE status = 'Matched' GROUP BY invoice_no) AS pay USING (invoice_no)
    WHERE b.overpaid > 0

    UNION ALL
    SELECT 'Payment not matched', 'Unallocated receipts', r.payment_id, r.distributor_id, d.sales_rep,
           r.payment_date, r.amount, r.reason
    FROM payment_review_list AS r JOIN clean_distributors AS d USING (distributor_id)

    UNION ALL
    -- Paid something, but not all, and not the usual 60% or 40% part payment.
    SELECT 'Unexplained short payment', 'Unpaid debt', invoice_no, distributor_id, sales_rep,
           invoice_date, unpaid,
           'Paid ' || received || ' of ' || correct_amount || ', not the usual 60% or 40% part payment'
    FROM invoice_balances
    WHERE received > 0 AND unpaid > 0
      AND abs(received - correct_amount * 0.6) > 1
      AND abs(received - correct_amount * 0.4) > 1

    UNION ALL
    -- Added in stage 9. Late payment is normal here, but more than 90 days with no payment
    -- at all is not. Reversed payments are already listed above, so they are left out.
    SELECT 'Old invoice, nothing received', 'Unpaid debt', invoice_no, distributor_id, sales_rep,
           invoice_date, unpaid,
           'Due ' || due_date || ', ' || (DATE '2025-12-31' - due_date) || ' days overdue, no payment received'
    FROM invoice_balances
    WHERE received = 0 AND unpaid > 0
      AND DATE '2025-12-31' - due_date > 90
      AND invoice_no NOT IN (SELECT clean_reference(typed_reference) FROM clean_payments
                             WHERE is_reversed AND clean_reference(typed_reference) IS NOT NULL)
)
SELECT 'EX-' || lpad((row_number() OVER (
           ORDER BY f.category, f.exception_type, f.kes_value DESC, f.reference, f.evidence))::VARCHAR, 4, '0')
           AS exception_id,
       f.*, a.strength, a.suggested_action
FROM found AS f
LEFT JOIN exception_actions AS a USING (exception_type);

CREATE OR REPLACE TABLE exception_summary AS
SELECT category, exception_type, strength, count(*) AS exceptions, sum(kes_value) AS kes_value
FROM exceptions
GROUP BY category, exception_type, strength
ORDER BY category, kes_value DESC;

-- Exceptions must agree with the separate figures from stage 6.
CREATE OR REPLACE TABLE exception_control AS
SELECT k.figure, k.kes AS stage_6_kes, sum(e.kes_value) AS exceptions_kes,
       k.kes - sum(e.kes_value) AS difference
FROM key_figures AS k
JOIN exceptions AS e ON e.category = k.figure
GROUP BY k.figure_no, k.figure, k.kes
ORDER BY k.figure_no;


-- 3. Overdue ageing at 31 December 2025 --------------------------------------------------------
-- days_overdue counts from the due date (invoice date + credit days), not the invoice date.
CREATE OR REPLACE TABLE invoice_ageing AS
WITH unpaid_invoices AS (
    SELECT *, DATE '2025-12-31' - due_date AS days_overdue
    FROM invoice_balances
    WHERE unpaid > 0
)
SELECT invoice_no, distributor_id, sales_rep, invoice_date, due_date, has_delivery,
       correct_amount, received, unpaid, days_overdue,
       CASE WHEN days_overdue <= 0  THEN '1. Not due'
            WHEN days_overdue <= 30 THEN '2. 1-30 days'
            WHEN days_overdue <= 60 THEN '3. 31-60 days'
            WHEN days_overdue <= 90 THEN '4. 61-90 days'
            ELSE '5. Over 90 days' END AS age_band
FROM unpaid_invoices;

CREATE OR REPLACE TABLE ageing_summary AS
WITH bands (age_band) AS (
    VALUES ('1. Not due'), ('2. 1-30 days'), ('3. 31-60 days'), ('4. 61-90 days'), ('5. Over 90 days')
)
SELECT b.age_band, count(a.invoice_no) AS invoices, count(DISTINCT a.distributor_id) AS customers,
       coalesce(sum(a.unpaid), 0) AS kes,
       round(100 * coalesce(sum(a.unpaid), 0)::DOUBLE / sum(sum(a.unpaid)) OVER (), 1) AS pct_of_total
FROM bands AS b LEFT JOIN invoice_ageing AS a USING (age_band)
GROUP BY b.age_band
ORDER BY b.age_band;

CREATE OR REPLACE TABLE customer_ageing AS
SELECT d.distributor_id, d.distributor_name, d.region, d.sales_rep, d.credit_days,
       coalesce(sum(a.unpaid) FILTER (WHERE a.days_overdue <= 0), 0)              AS not_due,
       coalesce(sum(a.unpaid) FILTER (WHERE a.days_overdue BETWEEN 1 AND 30), 0)  AS days_1_30,
       coalesce(sum(a.unpaid) FILTER (WHERE a.days_overdue BETWEEN 31 AND 60), 0) AS days_31_60,
       coalesce(sum(a.unpaid) FILTER (WHERE a.days_overdue BETWEEN 61 AND 90), 0) AS days_61_90,
       coalesce(sum(a.unpaid) FILTER (WHERE a.days_overdue > 90), 0)              AS over_90,
       coalesce(sum(a.unpaid) FILTER (WHERE a.days_overdue > 0), 0)               AS total_overdue,
       coalesce(sum(a.unpaid), 0)                                                 AS total_unpaid
FROM clean_distributors AS d
LEFT JOIN invoice_ageing AS a USING (distributor_id)
GROUP BY d.distributor_id, d.distributor_name, d.region, d.sales_rep, d.credit_days
ORDER BY total_overdue DESC;
