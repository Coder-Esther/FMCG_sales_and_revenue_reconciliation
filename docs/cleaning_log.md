# Cleaning log (stage 3)

The data is simulated. This file is written by `src/run_cleaning.py`.

`kes_effect` is how much a rule changed the total. `kes_flagged` is the value marked for review, which is still included in the total.

## Rules

| rule_no | table_name | action | rule | reason | rows_affected | kes_effect | kes_flagged |
|---|---|---|---|---|---|---|---|
| 1 | clean_sales | Removed | Remove extra copies of identical invoice lines | 59 were delivered only once. The other is on an invoice not yet delivered | 60 | -1,556,078.00 | 0.00 |
| 2 | clean_sales | Converted | Read dates containing / as day/month/year | Deliveries follow 1 to 3 days later only when read this way | 3,957 | 0.00 | 0.00 |
| 3 | clean_sales | Filled | Calculate a blank quantity from line total, price and discount | The result equals the delivered quantity every time | 15 | 0.00 | 0.00 |
| 4 | clean_sales | Standardised | Drop the typed distributor name and use distributor_id | The ID is always valid, but the name is spelled many ways | 913 | 0.00 | 0.00 |
| 5 | clean_invoices | Flagged | Mark invoices that repeat another within 1 day and have no delivery | Strong signs of a duplicate, but a person should confirm (rows are invoices) | 18 | 0.00 | 3,066,172.80 |
| 6 | clean_deliveries | Flagged | Set a blank invoice number to unknown (NULL) | We do not guess which invoice it belongs to | 12 | 0.00 | 0.00 |
| 7 | clean_payments | Removed | Remove extra copies of identical M-Pesa rows | An M-Pesa transaction code belongs to one payment | 25 | -1,196,975.30 | 0.00 |
| 8 | clean_payments | Flagged | Mark reversed M-Pesa receipts | The money went back. Stage 6 takes them out as a visible step | 10 | 0.00 | 647,250.90 |
| 9 | clean_payments | Standardised | Link payer name to a distributor, ignoring capitals, spaces and Ltd/Limited | Names differ only in these ways | 410 | 0.00 | 0.00 |
| 10 | clean_payments | Converted | Split bank narration into payer name and typed reference | The bank puts both in one column | 1,396 | 0.00 | 0.00 |

## Control check

Both difference columns must be zero.

| area | raw_rows | rows_removed | clean_rows | row_difference | raw_kes | kes_effect | clean_kes | kes_difference |
|---|---|---|---|---|---|---|---|---|
| sales | 10,862 | 60 | 10,802 | 0 | 380,825,246.76 | -1,556,078.00 | 379,269,168.76 | 0.00 |
| payments | 2,923 | 25 | 2,898 | 0 | 315,651,869.53 | -1,196,975.30 | 314,454,894.23 | 0.00 |
