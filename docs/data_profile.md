# Data profile (stage 2)

The data is simulated. This file is written by `src/run_profiling.py`. Nothing has been fixed yet.

`kes_value` is the value of the affected records. It is not a loss, and the values must not be added together, because one record can appear in several checks.

## Tables and keys

| table_name | expected_key | row_count | distinct_keys | key_repeats |
|---|---|---|---|---|
| sales_invoices | invoice_no + product_code | 10,862 | 10,802 | 60 |
| deliveries | delivery_note_no + product_code | 10,611 | 10,611 | 0 |
| mpesa_payments | transaction_code | 1,527 | 1,502 | 25 |
| bank_payments | bank_reference | 1,396 | 1,396 | 0 |
| monthly_targets | month + distributor_id | 480 | 480 | 0 |
| credit_notes | credit_note_no | 195 | 195 | 0 |
| price_list | product_code + effective_from | 46 | 46 | 0 |
| distributors | distributor_id | 40 | 40 | 0 |
| products | product_code | 30 | 30 | 0 |

## Problems found

| check_no | table_name | kind | problem | rows_affected | kes_value |
|---|---|---|---|---|---|
| 1 | sales_invoices | Error | Invoice line appears more than once, identical in every column | 60 | 1,556,078.00 |
| 2 | sales_invoices | Investigate | Whole invoice repeated under a new number within 1 day, with no delivery (count is invoices) | 18 | 3,066,172.80 |
| 3 | sales_invoices | Error | Quantity is blank | 15 | 525,788.40 |
| 4 | sales_invoices | Format | Date written as day/month/year instead of year-month-day | 3,979 |  |
| 5 | sales_invoices | Format | Distributor name differs from the distributors file | 919 |  |
| 6 | deliveries | Error | Invoice number is blank | 12 |  |
| 7 | sales_invoices | Investigate | Invoice has no delivery, excluding check 2 (count is invoices) | 33 | 4,674,458.80 |
| 8 | mpesa_payments | Error | Receipt appears more than once, identical in every column | 25 | 1,196,975.30 |
| 9 | mpesa_payments | Error | Receipt was reversed, so the money was not kept | 10 | 647,250.90 |
| 10 | mpesa_payments | Error | Account reference is blank | 23 | 1,610,426.40 |
| 11 | mpesa_payments | Format | Account reference is not an exact invoice number | 74 | 4,860,355.34 |
| 12 | mpesa_payments | Format | Payer name differs from the distributors file | 230 |  |
| 13 | bank_payments | Error | Narration has no invoice number | 17 | 3,082,319.60 |
| 14 | bank_payments | Format | Narration has an invoice number that is not exact | 46 | 7,747,301.54 |
| 15 | bank_payments | Format | Payer name in narration differs from the distributors file | 180 |  |
| 16 | mpesa + bank | Investigate | Second receipt for the same invoice and amount, with a different code | 15 | 1,466,741.92 |

## Evidence

| check_no | evidence | result |
|---|---|---|
| 1 | Copied lines on invoices with no delivery yet, so the warehouse cannot confirm | 1 |
| 1 | Copied lines where the warehouse delivered the quantity only once | 59 |
| 2 | Exact receipts naming the 18 repeat invoices | 0 |
| 2 | Pairs with same customer and basket: days apart, later one delivered?, pairs | 1 days, false, 18; 72 days, true, 1 |
| 3 | Blank quantities where line total / net price equals the delivered quantity | 15 |
| 4 | Days from slash-dated invoice to delivery, read as day/month | 1 to 3 |
| 4 | Same, read as month/day (valid dates only) | -87 to 326 |
| 4 | Slash dates run from / to, read as day/month | 2025-09-01 to 2025-12-31 |
| 4 | Slash dates that would also be valid as month/day | 1617 |
| 5 | Different spellings in sales, for 40 distributors | 192 |
| 7 | Dates of invoices with no delivery, excluding check 2 | 2025-12-29 to 2025-12-31 |
| 11 | Examples of mistyped references | 1253, 457, INV 00077, INV-2025-O0460, INV202500264, inv-2025-00235 |
| 16 | Of those invoices, how many received more than the invoice total (before credit notes) | 15 |

## Checks that found nothing

| check_no | table_name | problem |
|---|---|---|
| 17 | sales_invoices | Date, price, discount or total cannot be read |
| 18 | all payments | Amount cannot be read, or is zero or negative |
| 19 | sales_invoices | Distributor or product code does not exist |
| 20 | deliveries | Filled-in invoice number does not exist in sales |
| 21 | credit_notes | Invoice number does not exist in sales |
| 22 | sales_invoices | One invoice has two dates or two customers |
