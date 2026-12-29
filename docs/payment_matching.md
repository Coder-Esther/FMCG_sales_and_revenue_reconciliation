# Payment matching (stage 5)

The data is simulated. This file is written by `src/run_payment_matching.py`.

## Results

| status | method | confidence | receipts | kes_value |
|---|---|---|---|---|
| Matched | 1. Exact reference | High | 2,728 | 296,507,240.45 |
| Matched | 2. Cleaned reference | High | 120 | 12,607,656.88 |
| Matched | 3. Payer, amount and date | Medium | 39 | 4,654,926.50 |
| Reversed | Not matched | None | 10 | 647,250.90 |
| Review | Not matched | None | 1 | 37,819.50 |

## How reliable is step 3?

Receipts with a known invoice were matched again with the reference hidden.

| outcome | receipts |
|---|---|
| Matched to the right invoice | 2,644 |
| No match, sent to review | 84 |

## Receipts to review

These are not matched. Any invoice shown is a suggestion for a person to check.

| payment_id | payment_date | distributor_name | amount | possible_invoices | reason |
|---|---|---|---|---|---|
| TYYBJSUW7C | 2025-12-30 | Makini Enterprises Ltd | 37,819.50 | 1 | INV-2025-02694 could be a part payment (60% or 40%) |

## Invoices that received more than was due

Money that may belong to the customer. To investigate, not proof of an error.

| invoice_no | distributor_id | amount_due | receipts | received | overpaid | repeated_amounts |
|---|---|---|---|---|---|---|
| INV-2025-01163 | D007 | 389,295.20 | 2 | 778,590.40 | 389,295.20 | 1 |
| INV-2025-01855 | D035 | 350,870.00 | 2 | 701,740.00 | 350,870.00 | 1 |
| INV-2025-00277 | D008 | 216,540.00 | 2 | 433,080.00 | 216,540.00 | 1 |
| INV-2025-00210 | D022 | 232,370.00 | 3 | 371,792.00 | 139,422.00 | 1 |
| INV-2025-00501 | D005 | 93,385.00 | 2 | 186,770.00 | 93,385.00 | 1 |
| INV-2025-01527 | D032 | 61,047.00 | 2 | 122,094.00 | 61,047.00 | 1 |
| INV-2025-01386 | D021 | 50,300.00 | 2 | 100,600.00 | 50,300.00 | 1 |
| INV-2025-01157 | D022 | 103,246.00 | 3 | 144,544.40 | 41,298.40 | 1 |
| INV-2025-00243 | D001 | 34,086.00 | 2 | 68,172.00 | 34,086.00 | 1 |
| INV-2025-00498 | D030 | 27,398.00 | 2 | 54,796.00 | 27,398.00 | 1 |
| INV-2025-00088 | D009 | 35,711.20 | 3 | 57,137.92 | 21,426.72 | 1 |
| INV-2025-01439 | D035 | 18,480.00 | 2 | 36,960.00 | 18,480.00 | 1 |
| INV-2025-00098 | D038 | 23,400.00 | 3 | 32,760.00 | 9,360.00 | 1 |
| INV-2025-00723 | D029 | 21,060.00 | 3 | 29,484.00 | 8,424.00 | 1 |
| INV-2025-00994 | D036 | 5,409.60 | 2 | 10,819.20 | 5,409.60 | 1 |
