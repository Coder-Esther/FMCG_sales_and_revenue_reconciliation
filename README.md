# FMCG Sales and Revenue Reconciliation

> **The data in this project is simulated.** The company, distributors, people and transactions are invented.

The finance manager of an FMCG distributor in Kenya says:

> "Sales reports one revenue figure, the warehouse suggests another, and the money received matches neither. Tell me what we really sold, what we were paid, who owes us, and where we are losing money."

This project answers that with SQL (DuckDB), Python and a data model for Power BI.

**Start here:** [one-page summary for the finance manager](docs/finance_summary.md)

## The answer

| Question | KES |
|---|---|
| What did we really sell? | 374,308,957 |
| What were we paid? | 313,807,643 |
| What do customers owe at 31 December 2025? | 62,060,357 |
| How much of that is overdue? | 15,268,428 |

### From the sales report to correct net sales

| Step | KES |
|---|---|
| Raw sales file | 380,825,247 |
| Exact copies of invoice lines | -1,556,078 |
| Suspected repeat invoices | -3,066,173 |
| Line totals that were too high | -55,364 |
| Credit notes | -1,514,536 |
| Short deliveries with no credit note | -324,139 |
| **Correct net sales** | **374,308,957** |

The [full reconciliation](docs/reconciliation.md) also covers receipts, the warehouse and the amount owed. Every bridge adds up to the cent.

## What I found

- **Late payment is normal for these customers.** Only 11.8% of the money received arrived on time.
- **Reversed payments were easy to miss.** All 10 invoices with a reversed M-Pesa payment are still unpaid.
- **Payments back up the delivery records.** On all 35 short deliveries with no credit note, the customer paid only for the goods they received.
- **Under-billing, overstated sales, overstated receipts, money owed to customers and unpaid debt are kept separate.** They mean different things, so adding them into one "money lost" figure would be wrong.

## How it works

| Stage | What happens | Result |
|---|---|---|
| 1. Protect | Save a fingerprint of each raw file, so any change is detected | `data/raw_fingerprints.json` |
| 2. Profile | List problems before fixing anything | [Data profile](docs/data_profile.md) |
| 3. Clean | Build clean tables and log every rule, with rows and KES | [Cleaning log](docs/cleaning_log.md) |
| 4. Check sales | Compare invoices with prices, discounts, arithmetic and deliveries | [Sales checks](docs/sales_checks.md) |
| 5. Match payments | Exact reference, then cleaned reference, then payer, amount and date | [Payment matching](docs/payment_matching.md) |
| 6. Reconcile | Build the bridges and the amount owed | [Reconciliation](docs/reconciliation.md) |
| 7. List exceptions | Give each one evidence and an action, and age the debt | [Exceptions and debt](docs/exceptions_and_debt.md) |
| 8. Measure | Targets, margin, returns and payment speed | [Performance](docs/performance.md) |
| 9. Test | Compare the results with an answer key | [Key check](docs/key_check.md) |
| 10. Export | Star schema, DAX measures and page layouts for Power BI | [Build guide](docs/power_bi_guide.md) |

## How I know it is right

- **Raw data never changes.** A test compares every raw file with its saved fingerprint.
- **Every join is checked.** Row counts and KES totals must be the same before and after.
- **Totals are calculated twice,** by different routes, and must agree. One test removes a payment on purpose to prove the check can fail.
- **Payment matching was tested.** I hid the invoice number on 2,728 receipts and matched them again by payer, amount and date: 2,644 went to the right invoice, 84 went to review and none went to a wrong invoice.
- **Results were compared with an answer key.** The errors were planted, so I could check them only after finishing. I found 484 of 513 before any fix and 512 after one fix, with no wrong flags in the key's categories.

A high score on simulated data does not promise the same on real data. Planted errors follow neat patterns, and real records are messier.

## Decisions and limits

- **Suspected repeat invoices are left out of sales.** They have the same customer and basket as another invoice, a date one day later and no delivery. A person should still confirm them.
- **Short deliveries reduce sales even without a credit note,** because the customer never received the goods.
- **Under-billing is not added to sales or debt,** because it was never invoiced.
- **Uncertain payments are not forced.** One receipt is still on the review list.
- **Margin uses one cost per product for the year.** The data has no cost history, so the margin after the July price rise may be too high.
- **An exception is something to investigate,** not proof of fraud.

## Run it yourself

You need Python 3.14. These commands are for Windows PowerShell.

```powershell
py -3.14 -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt

.venv\Scripts\python src/run_profiling.py
.venv\Scripts\python src/run_cleaning.py
.venv\Scripts\python src/run_sales_checks.py
.venv\Scripts\python src/run_payment_matching.py
.venv\Scripts\python src/run_reconciliation.py
.venv\Scripts\python src/run_exceptions.py
.venv\Scripts\python src/run_performance.py
.venv\Scripts\python src/run_powerbi_export.py

.venv\Scripts\python -m pytest
```

The answer key is not in this repository, so the comparison in stage 9 cannot be run again without it.

## Folders

| Folder | Contents |
|---|---|
| `data/raw` | Original CSV files, never edited ([description](data/DATA_README.md)) |
| `sql` | SQL files, numbered in the order they run |
| `src` | Python scripts that run the SQL and write the reports |
| `tests` | Automated checks |
| `docs` | Reports, the finance summary and the Power BI guide |
| `outputs` | Result tables, with the Power BI files in `outputs/powerbi` |
