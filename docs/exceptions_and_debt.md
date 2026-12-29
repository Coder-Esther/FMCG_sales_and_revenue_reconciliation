# Exceptions and overdue debt at 31 December 2025 (stage 7)

The data is simulated. This file is written by `src/run_exceptions.py`.

An exception is something to investigate. It is not proof of fraud or of a mistake by any person. Late payment and normal part payments are not exceptions.

## Exceptions by type

Categories mean different things. Do not add them together. The full list is in `outputs/exceptions.csv`.

| category | exception_type | strength | exceptions | kes_value |
|---|---|---|---|---|
| Money that may be owed to customers | Suspected double payment | Likely | 15 | 1,466,741.92 |
| Money that may be owed to customers | Customer paid an overcharge | Strong | 6 | 54,482.22 |
| Overstated receipts | Copied M-Pesa row | Strong | 25 | 1,196,975.30 |
| Overstated receipts | Reversed M-Pesa receipt | Strong | 10 | 647,250.90 |
| Overstated sales | Suspected repeat invoice | Likely | 18 | 3,066,172.80 |
| Overstated sales | Copied invoice line | Strong | 60 | 1,556,078.00 |
| Overstated sales | Short delivery not credited | Strong | 35 | 324,139.10 |
| Overstated sales | Line total too high | Strong | 7 | 55,363.82 |
| Possible under-billing | Delivery with no invoice | Likely | 12 | 582,168.10 |
| Timing | Invoiced at year-end, not yet delivered | Unclear | 33 | 4,674,458.80 |
| Unallocated receipts | Payment not matched | Unclear | 1 | 37,819.50 |
| Under-billing | Discount above approved | Strong | 40 | 216,790.40 |
| Under-billing | Old price used | Strong | 45 | 131,039.90 |
| Under-billing | Line total too low | Strong | 13 | 17,868.86 |
| Unpaid debt | Old invoice, nothing received | Strong | 28 | 2,755,871.90 |
| Unpaid debt | Unexplained short payment | Unclear | 30 | 611,399.00 |

## Suggested actions

| exception_type | suggested_action |
|---|---|
| Copied invoice line | Remove the copy from the sales report and find out how it was loaded twice |
| Suspected repeat invoice | Ask the sales rep and customer whether there was a second order. If not, cancel the invoice |
| Line total too high | Correct the invoice and credit the customer |
| Short delivery not credited | Check the signed delivery note, then issue a credit note |
| Old price used | Check whether the old price was agreed. If not, update the price in the system |
| Discount above approved | Ask who approved the discount and record the approval |
| Line total too low | Correct the invoice and decide whether to bill the difference |
| Delivery with no invoice | Find the signed delivery note and invoice the customer if the goods were received |
| Copied M-Pesa row | Remove the copy and check how the statement was imported |
| Reversed M-Pesa receipt | Do not count as paid. Confirm whether the customer has paid again |
| Suspected double payment | Confirm with the customer, then refund or use against another invoice |
| Customer paid an overcharge | Refund the difference or use it against another invoice |
| Payment not matched | Ask the customer which invoice this pays |
| Unexplained short payment | Ask the customer why less was paid. There may be a dispute we have not recorded |
| Old invoice, nothing received | Contact the customer, confirm they received the goods and agree a payment date |
| Invoiced at year-end, not yet delivered | Confirm the goods were delivered in January and decide which year the sale belongs to |

## Check against stage 6

| figure | stage_6_kes | exceptions_kes | difference |
|---|---|---|---|
| Under-billing | 365,699.16 | 365,699.16 | 0.00 |
| Possible under-billing | 582,168.10 | 582,168.10 | 0.00 |
| Overstated sales | 5,001,753.72 | 5,001,753.72 | 0.00 |
| Overstated receipts | 1,844,226.20 | 1,844,226.20 | 0.00 |
| Money that may be owed to customers | 1,521,224.14 | 1,521,224.14 | 0.00 |

## Overdue ageing

| age_band | invoices | customers | kes | pct_of_total |
|---|---|---|---|---|
| 1. Not due | 355 | 40 | 46,791,929.57 | 75.4 |
| 2. 1-30 days | 106 | 30 | 10,685,791.68 | 17.2 |
| 3. 31-60 days | 7 | 5 | 568,114.40 | 0.9 |
| 4. 61-90 days | 2 | 2 | 14,555.00 | 0.0 |
| 5. Over 90 days | 66 | 30 | 3,999,966.80 | 6.4 |

## Ten customers with the most overdue

| distributor_name | sales_rep | credit_days | not_due | days_1_30 | days_31_60 | days_61_90 | over_90 | total_overdue |
|---|---|---|---|---|---|---|---|---|
| Zawadi Enterprises Ltd | REP02 | 45 | 7,799,167.50 | 1,070,536.00 | 0.00 | 0.00 | 816,469.50 | 1,887,005.50 |
| Ushindi Distributors Ltd | REP03 | 30 | 798,925.40 | 720,064.80 | 0.00 | 0.00 | 288,076.20 | 1,008,141.00 |
| Amani Wholesalers Ltd | REP09 | 14 | 579,660.00 | 916,936.00 | 0.00 | 0.00 | 39,800.00 | 956,736.00 |
| Bidii Enterprises Ltd | REP07 | 45 | 5,586,931.00 | 566,949.60 | 0.00 | 0.00 | 315,854.00 | 882,803.60 |
| Ufanisi Enterprises Ltd | REP05 | 45 | 4,850,766.00 | 596,720.00 | 0.00 | 0.00 | 279,465.00 | 876,185.00 |
| Faraja Traders Ltd | REP07 | 14 | 683,089.40 | 573,192.20 | 250,507.60 | 0.00 | 30,798.00 | 854,497.80 |
| Tumaini Enterprises Ltd | REP02 | 30 | 413,160.00 | 812,760.00 | 0.00 | 0.00 | 14,500.00 | 827,260.00 |
| Ushindi Wholesalers Ltd | REP09 | 30 | 1,756,571.60 | 761,924.52 | 0.00 | 0.00 | 24,087.00 | 786,011.52 |
| Shujaa Distributors Ltd | REP01 | 30 | 1,772,643.00 | 683,895.50 | 0.00 | 0.00 | 43,433.00 | 727,328.50 |
| Pamoja Distributors Ltd | REP01 | 30 | 1,080,470.00 | 527,690.00 | 0.00 | 0.00 | 198,880.00 | 726,570.00 |
