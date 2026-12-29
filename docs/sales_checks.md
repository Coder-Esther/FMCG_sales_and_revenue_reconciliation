# Sales checks (stage 4)

The data is simulated. This file is written by `src/run_sales_checks.py`.

A finding is something to investigate, not proof of wrongdoing. Categories mean different things, so they must not be added into one figure.

## Findings

| category | finding_type | findings | kes_value |
|---|---|---|---|
| Overstated sales | Suspected repeat invoice | 18 | 3,066,172.80 |
| Overstated sales | Short delivery not credited | 35 | 324,139.10 |
| Overstated sales | Line total too high | 7 | 55,363.82 |
| Possible under-billing | Delivery with no invoice | 12 | 582,168.10 |
| Timing | Invoiced at year-end, not yet delivered | 33 | 4,674,458.80 |
| Under-billing | Discount above approved | 40 | 216,790.40 |
| Under-billing | Old price used | 45 | 131,039.90 |
| Under-billing | Line total too low | 13 | 17,868.86 |

## Discounts above the approved rate, by sales rep

| sales_rep | invoice_lines | lines_above_approved | pct_of_lines | kes_value |
|---|---|---|---|---|
| REP09 | 1,885 | 12 | 0.64 | 74,436.60 |
| REP02 | 1,524 | 6 | 0.39 | 36,021.60 |
| REP07 | 1,291 | 3 | 0.23 | 31,688.80 |
| REP05 | 1,254 | 7 | 0.56 | 31,256.40 |
| REP10 | 862 | 5 | 0.58 | 21,702.00 |
| REP06 | 712 | 2 | 0.28 | 12,792.00 |
| REP04 | 786 | 3 | 0.38 | 6,790.00 |
| REP01 | 1,127 | 1 | 0.09 | 1,323.00 |
| REP08 | 610 | 1 | 0.16 | 780.00 |
| REP03 | 751 | 0 | 0.0 | 0.00 |

## Credit notes

| reason | credit_notes | kes_value | wrong_amount | quantity_not_short |
|---|---|---|---|---|
| Short delivery | 108 | 940,690.80 | 0 | 0 |
| Customer return | 28 | 207,316.70 | 0 | 0 |
| Expired goods | 33 | 199,522.70 | 0 | 0 |
| Damaged goods | 26 | 167,005.70 | 0 | 0 |

## Join control

Rows and KES must be the same before and after.

| joined_data | rows_before | rows_after | kes_before | kes_after |
|---|---|---|---|---|
| Sales lines | 10,802 | 10,802 | 379,269,168.76 | 379,269,168.76 |
| Credit notes | 195 | 195 | 1,514,535.90 | 1,514,535.90 |
