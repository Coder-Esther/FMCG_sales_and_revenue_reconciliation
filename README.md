# FMCG Sales and Revenue Reconciliation

**The data in this project is simulated.** The company, distributors, people and transactions are invented.

An FMCG distributor's sales, warehouse and payment records disagree. This project works out what was really sold, what was paid, who still owes money and where money is being lost.

**Status:** stage 10 of 11 (Power BI export) is complete. See the [problems found](docs/data_profile.md), the [cleaning log](docs/cleaning_log.md), the [sales checks](docs/sales_checks.md), the [payment matching](docs/payment_matching.md), the [reconciliation](docs/reconciliation.md), the [exceptions and overdue debt](docs/exceptions_and_debt.md), the [performance results](docs/performance.md), the [answer key check](docs/key_check.md) and the [Power BI build guide](docs/power_bi_guide.md).

## Set up (Windows PowerShell, Python 3.14)

```powershell
py -3.14 -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt
.venv\Scripts\python -m pytest
```

## Run

```powershell
.venv\Scripts\python src/run_profiling.py
.venv\Scripts\python src/run_cleaning.py
.venv\Scripts\python src/run_sales_checks.py
.venv\Scripts\python src/run_payment_matching.py
.venv\Scripts\python src/run_reconciliation.py
.venv\Scripts\python src/run_exceptions.py
.venv\Scripts\python src/run_performance.py
.venv\Scripts\python src/run_powerbi_export.py
```

## Folders

| Folder | Contents |
|---|---|
| `data/raw` | Original CSV files, never edited |
| `sql` | SQL files, numbered in the order they run |
| `src` | Python scripts |
| `tests` | Automated checks |
| `outputs` | Files the code produces |
| `docs` | Cleaning log and write-up |

See [data/DATA_README.md](data/DATA_README.md) for a description of each data file.
