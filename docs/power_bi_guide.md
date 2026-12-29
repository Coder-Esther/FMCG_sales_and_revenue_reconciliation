# Power BI build guide (stage 10)

The data is simulated. Put this on the summary page of the dashboard too.

You need:
- the 11 CSV files in `outputs/powerbi`
- the measures in [power_bi_measures.dax](power_bi_measures.dax)
- the expected results in [power_bi_check_values.md](power_bi_check_values.md)

## 1. Load the data

1. Turn off **File > Options > Data Load > Auto date/time**. We have our own date table.
2. Use **Get data > Text/CSV** for each file. Keep the file name as the table name.
3. Choose **Transform data** and check the types:
   - columns with "date" in the name, and `month_start`: **Date**
   - KES columns: **Fixed decimal number**
   - `days_overdue`, `days_to_pay`, `days_after_due`, `used_for_speed`, `age_band_id`: **Whole number**
   - IDs and codes: **Text**

## 2. Build the star

Remove any relationships Power BI guessed, then create these. All are **one-to-many** with
**single** cross-filter direction. The dimension is always the "one" side.

| Dimension | Fact | Join |
|---|---|---|
| dim_date[date] | fact_sales | invoice_date |
| dim_date[date] | fact_invoices | invoice_date |
| dim_date[date] | fact_payments | payment_date |
| dim_date[date] | fact_targets | month_start |
| dim_date[date] | fact_exceptions | exception_date |
| dim_distributor[distributor_id] | fact_sales, fact_invoices, fact_payments, fact_targets, fact_exceptions | distributor_id |
| dim_product[product_code] | fact_sales | product_code |
| dim_exception_type[exception_type] | fact_exceptions | exception_type |
| dim_age_band[age_band_id] | fact_invoices | age_band_id |

`bridge_steps` has **no relationship**. Its totals are fixed, so slicers must not change them.

Then:
- Mark `dim_date` as the date table, using `date`.
- Sort `month_name` by `month_number`, and `age_band` by `age_band_id` (**Column tools > Sort by column**).
- Hide the ID and number columns in the fact tables, so that you use measures instead.
  Keep `kes_value`, `exception_id`, `reference` and `evidence` in `fact_exceptions` visible for page 4.

## 3. Add the measures

**Quick way:** open **DAX query view**, paste the whole of `power_bi_measures.dax`, and select **Run**.
The result lists the measures to compare with the check values. Then select **Update model with changes**.

**By hand:** if your version does not have that option, use **New measure** and paste one at a time.
Leave out the word `MEASURE` and the table name, for example `Net Sales = SUM ( fact_sales[net_sales] )`.

Format the `%` measures as percentages with 1 decimal place, days with 1 decimal place, and KES as
whole numbers with a thousands separator.

## 4. Build the pages

Use a 1280 x 720 page. Put the title at the top left, the cards in one row below it, then the charts.
Use one main colour, grey for comparison, and red only for overdue debt.

### Page 1: Summary
*Question: what did we sell, what were we paid, and who owes us?*

| Position | Visual | Fields |
|---|---|---|
| Top row | 5 cards | Net Sales, Valid Receipts, Unpaid Total, Overdue, Margin % |
| Middle left (wide) | Columns with a line | Axis: month_name. Columns: Net Sales. Line: Sales Target |
| Middle right | Bar chart | region by Target % |
| Bottom | 5 small cards, spaced apart | Under-billing, Possible Under-billing, Overstated Sales, Overstated Receipts, May Owe Customers |
| Footer | Text | "Simulated data. The figures in the bottom row mean different things and must not be added together." |

Do not add a slicer for date here. Net Sales would change by invoice date and Valid Receipts by payment
date, so the two would no longer describe the same sales.

### Page 2: Reconciliation
*Question: why do sales, the warehouse and the money received not agree?*

| Position | Visual | Fields |
|---|---|---|
| Top left | Slicer (buttons, single select) | bridge |
| Top right | Card | Bridge Check, titled "Difference (must be 0)" |
| Left half | Table | step_label, Bridge KES |
| Right half | Waterfall | Category: step_label. Y axis: Bridge Change |

Filter the waterfall to `kind = change`. If it included the KES 380 million starting figure, every
correction would be too small to see. Turn off its Total column if your version allows it. If not, rename
the total to "All changes".

### Page 3: Debt
*Question: who owes us, and how late are they?*

| Position | Visual | Fields |
|---|---|---|
| Top row | 4 cards | Unpaid Total, Overdue, Over 90 Days, Customers Overdue |
| Middle left | Column chart | age_band by Unpaid Total. Filter out "Paid" |
| Middle right | Bar chart, top 10 | distributor_name by Overdue |
| Bottom | Table | distributor_name, credit_days, Unpaid Total, Overdue, Over 90 Days, Avg Days To Pay, May Owe Customers |
| Left side | Slicers | region, sales_rep |

Do not add a date slicer. The debt is fixed at 31 December 2025, so a date filter would hide old invoices.

### Page 4: Exceptions
*Question: what should we investigate first?*

| Position | Visual | Fields |
|---|---|---|
| Top | Text | "An exception is something to investigate. It is not proof of fraud." |
| Top right | Card | Exception Count |
| Left side | Slicers | exception_category (single select), strength, region |
| Middle | Bar chart | exception_type by Exception KES |
| Bottom | Table | exception_id, exception_type, distributor_name, reference, kes_value, evidence, suggested_action |

In the table, set `kes_value` to **Don't summarize**, so it never shows a grand total.

### Page 5: Distributors
*Question: how is each customer doing?*

| Position | Visual | Fields |
|---|---|---|
| Top left | Slicer (dropdown, single select) | distributor_name |
| Top row | 5 cards | Net Sales, Target %, Margin %, Returns %, Paid On Time % |
| Middle left | Scatter chart | X: Net Sales. Y: Avg Days Late. Size: Overdue. Details: distributor_name |
| Middle right | Bar chart | product_category by Net Sales |
| Bottom | Table | distributor_name, region, sales_rep, Net Sales, Target %, Margin %, Avg Days To Pay, Overdue |

Use **Format > Edit interactions** so the distributor slicer does not filter the scatter chart. Otherwise it
shows a single dot.

## 5. Check before you share it

1. Compare every measure with [power_bi_check_values.md](power_bi_check_values.md), with no slicers applied.
2. Bridge Check must be 0.
3. Select one region and confirm that the cards change.
4. On page 4, clear the category slicer. Exception KES should show no total.

## Common problems

| Problem | Likely cause |
|---|---|
| The same number repeats on every row | A relationship is missing, or the field does not describe that fact (for example receipts by product) |
| Months are in alphabetical order | `month_name` is not sorted by `month_number` |
| Sales Target is blank | A product is selected. There are no targets by product |
| Net Sales is much too high | A relationship is many-to-many. Check that the dimension is on the "one" side |
