-- 1. Number identical sales lines: 1 = keep, 2 or more = extra copy.
CREATE TABLE step_sales_numbered AS
SELECT *, row_number() OVER (
    PARTITION BY invoice_no, invoice_date, distributor_id, distributor_name, sales_rep,
                 product_code, qty_cases, unit_price, discount_pct, line_total
) AS copy_no
FROM raw_sales_invoices;

-- Extra copies are kept here, so nothing disappears without a record.
CREATE TABLE removed_sales_copies AS
SELECT * EXCLUDE (copy_no) FROM step_sales_numbered WHERE copy_no > 1;

-- 2. One row per invoice and product, with real dates and numbers.
-- The distributor name is left out: distributor_id gives us the correct name.
CREATE TABLE clean_sales AS
SELECT
    invoice_no,
    CASE WHEN invoice_date LIKE '%/%'
         THEN strptime(invoice_date, '%d/%m/%Y')
         ELSE strptime(invoice_date, '%Y-%m-%d')
    END::DATE AS invoice_date,
    distributor_id,
    sales_rep,
    product_code,
    -- Blank quantity: work it out from line_total = quantity x price less discount.
    CASE WHEN qty_cases <> '' THEN qty_cases::INTEGER
         ELSE round(line_total::DOUBLE / (unit_price::DOUBLE * (1 - discount_pct::DOUBLE / 100)))::INTEGER
    END AS qty_cases,
    CASE WHEN qty_cases <> '' THEN 'recorded' ELSE 'calculated' END AS qty_source,
    unit_price::DECIMAL(18,2)  AS unit_price,
    discount_pct::DECIMAL(5,2) AS discount_pct,
    line_total::DECIMAL(18,2)  AS line_total
FROM step_sales_numbered
WHERE copy_no = 1;

-- 3. Deliveries. A blank invoice number becomes NULL, which means "unknown".
CREATE TABLE clean_deliveries AS
SELECT delivery_note_no, delivery_date::DATE AS delivery_date,
       nullif(invoice_no, '') AS invoice_no,
       distributor_id, product_code, qty_delivered::INTEGER AS qty_delivered
FROM raw_deliveries;

CREATE TABLE clean_credit_notes AS
SELECT credit_note_no, date::DATE AS credit_date, invoice_no, product_code,
       qty_cases::INTEGER AS qty_cases, amount::DECIMAL(18,2) AS amount, reason
FROM raw_credit_notes;

-- 4. One row per invoice. A suspected repeat is flagged, not removed.
CREATE TABLE clean_invoices AS
WITH totals AS (
    SELECT invoice_no, distributor_id, sales_rep, invoice_date,
           count(*) AS line_count,
           sum(line_total) AS invoice_total,
           string_agg(product_code || ':' || line_total, ', ' ORDER BY product_code) AS basket,
           invoice_no IN (SELECT invoice_no FROM clean_deliveries WHERE invoice_no IS NOT NULL) AS has_delivery
    FROM clean_sales
    GROUP BY invoice_no, distributor_id, sales_rep, invoice_date
),
repeats AS (
    SELECT later.invoice_no, min(earlier.invoice_no) AS repeats_invoice_no
    FROM totals AS later
    JOIN totals AS earlier
      ON  later.distributor_id = earlier.distributor_id
      AND later.basket         = earlier.basket
      AND later.invoice_no     > earlier.invoice_no
      AND later.invoice_date - earlier.invoice_date BETWEEN 0 AND 1
    WHERE NOT later.has_delivery
    GROUP BY later.invoice_no
)
SELECT t.* EXCLUDE (basket),
       r.repeats_invoice_no,
       r.invoice_no IS NOT NULL AS is_suspected_repeat
FROM totals AS t
LEFT JOIN repeats AS r USING (invoice_no);
