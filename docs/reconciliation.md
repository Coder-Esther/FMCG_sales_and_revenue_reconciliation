# Reconciliation at 31 December 2025 (stage 6)

The data is simulated. This file is written by `src/run_reconciliation.py`.

Each total is calculated separately from the steps above it. `difference` must be zero.

## Bridge 1. Sales

| kind | step | kes | difference |
|---|---|---|---|
| start | Sales in the raw invoice file | 380,825,246.76 |  |
| change | Remove exact copies of invoice lines | -1,556,078.00 |  |
| change | Remove suspected repeat invoices | -3,066,172.80 |  |
| change | Correct line totals that were too high | -55,363.82 |  |
| change | Less credit notes issued | -1,514,535.90 |  |
| change | Less short deliveries with no credit note | -324,139.10 |  |
| total | Correct net sales | 374,308,957.14 | 0.00 |

## Bridge 2. Receipts

| kind | step | kes | difference |
|---|---|---|---|
| start | Receipts in the raw M-Pesa and bank files | 315,651,869.53 |  |
| change | Remove exact copies of M-Pesa rows | -1,196,975.30 |  |
| change | Remove reversed M-Pesa receipts | -647,250.90 |  |
| total | Valid receipts (money really received) | 313,807,643.33 | 0.00 |
| change | Less paid above the correct invoice amount | -1,521,224.14 |  |
| change | Less received but not matched to an invoice | -37,819.50 |  |
| total | Receipts that pay for correct sales | 312,248,599.69 | 0.00 |

## Bridge 3. Warehouse

| kind | step | kes | difference |
|---|---|---|---|
| start | Correct net sales | 374,308,957.14 |  |
| change | Less year-end invoices not yet delivered | -4,674,458.80 |  |
| change | Add back goods delivered, then returned, damaged or expired | 573,845.10 |  |
| change | Add line totals that were billed too low | 17,868.86 |  |
| change | Add deliveries with no invoice (estimated value) | 582,168.10 |  |
| total | Value of goods delivered | 370,808,380.40 | 0.00 |

## Bridge 4. Amount owed

| kind | step | kes | difference |
|---|---|---|---|
| start | Correct net sales | 374,308,957.14 |  |
| change | Less valid receipts | -313,807,643.33 |  |
| change | Add back overpayments (they do not reduce what others owe) | 1,521,224.14 |  |
| change | Add back the receipt still under review | 37,819.50 |  |
| total | Unpaid invoices at 31 December 2025 | 62,060,357.45 | 0.00 |

## What the unpaid amount is made of

| goods | due_status | invoices | kes |
|---|---|---|---|
| Goods delivered | Not yet due | 322 | 42,117,470.77 |
| Goods delivered | Overdue | 181 | 15,268,427.88 |
| Goods not yet delivered at year-end | Not yet due | 33 | 4,674,458.80 |

## Separate measures

These mean different things. Never add them together.

| figure_no | figure | meaning | kes |
|---|---|---|---|
| 1 | Under-billing | Goods sold for less than they should have been | 365,699.16 |
| 2 | Possible under-billing | Deliveries with no invoice (estimate, to investigate) | 582,168.10 |
| 3 | Overstated sales | Copied lines, suspected repeats, totals too high and uncredited short deliveries | 5,001,753.72 |
| 4 | Overstated receipts | Copied and reversed M-Pesa rows | 1,844,226.20 |
| 5 | Money that may be owed to customers | Paid above the correct invoice amount | 1,521,224.14 |
| 6 | Unpaid invoices | Owed to us at 31 December 2025, due or not yet due | 62,060,357.45 |

## Ten customers who owe the most

| distributor_id | distributor_name | region | correct_net_sales | receipts_matched | owes_us | we_may_owe | receipts_under_review |
|---|---|---|---|---|---|---|---|
| D022 | Zawadi Enterprises Ltd | Western | 32,064,320.20 | 22,558,867.60 | 9,686,173.00 | 180,720.40 | 0.00 |
| D007 | Bidii Enterprises Ltd | Eastern | 26,429,454.80 | 20,349,015.40 | 6,469,734.60 | 389,295.20 | 0.00 |
| D035 | Ufanisi Enterprises Ltd | Coast | 31,019,893.60 | 25,670,204.60 | 5,726,951.00 | 377,262.00 | 0.00 |
| D012 | Baraka Traders Ltd | Rift Valley | 31,146,837.07 | 25,961,145.57 | 5,222,171.50 | 36,480.00 | 0.00 |
| D009 | Ushindi Wholesalers Ltd | Eastern | 27,561,769.00 | 25,040,612.60 | 2,542,583.12 | 21,426.72 | 0.00 |
| D011 | Shujaa Distributors Ltd | Coast | 12,702,127.00 | 10,202,155.50 | 2,499,971.50 | 0.00 | 0.00 |
| D019 | Ushindi Supplies Ltd | Eastern | 31,388,831.20 | 29,157,188.10 | 2,231,643.10 | 0.00 | 0.00 |
| D030 | Baraka Enterprises Ltd | Rift Valley | 7,592,306.80 | 5,769,124.80 | 1,850,580.00 | 27,398.00 | 0.00 |
| D003 | Ushindi Distributors Ltd | Coast | 5,851,021.40 | 4,043,955.00 | 1,807,066.40 | 0.00 | 0.00 |
| D031 | Pamoja Distributors Ltd | Eastern | 7,875,341.00 | 6,068,301.00 | 1,807,040.00 | 0.00 | 0.00 |
