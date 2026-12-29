-- Lookup tables. The profile found no problems here, so we only set the data types.

CREATE TABLE clean_products AS
SELECT product_code, product_name, category, unit_cost::DECIMAL(18,2) AS unit_cost
FROM raw_products;

CREATE TABLE clean_price_list AS
SELECT product_code, effective_from::DATE AS effective_from,
       list_price_per_case::DECIMAL(18,2) AS list_price
FROM raw_price_list;

CREATE TABLE clean_distributors AS
SELECT distributor_id, distributor_name, county, region, sales_rep,
       credit_days::INTEGER AS credit_days,
       approved_discount_pct::DECIMAL(5,2) AS approved_discount_pct
FROM raw_distributors;

CREATE TABLE clean_targets AS
SELECT (month || '-01')::DATE AS month_start, distributor_id,
       sales_target::DECIMAL(18,2) AS sales_target
FROM raw_monthly_targets;

-- Puts a company name in one standard form, so that
-- '  AMANI WHOLESALERS LTD', 'Amani Wholesalers Limited' and 'Amani Wholesalers' all match.
CREATE MACRO standard_name(name) AS
    regexp_replace(lower(trim(name)), '\s+(ltd|limited)\.?$', '');
