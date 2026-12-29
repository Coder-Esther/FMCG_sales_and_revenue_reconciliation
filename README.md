# FMCG Sales and Revenue Reconciliation

**The data in this project is simulated.** The company, distributors, people and transactions are invented.

An FMCG distributor's sales, warehouse and payment records disagree. This project works out what was really sold, what was paid, who still owes money and where money is being lost.

**Status:** stage 2 of 11 (data profiling) is complete. The problems are listed in [docs/data_profile.md](docs/data_profile.md). Nothing has been fixed yet.

## Set up (Windows PowerShell, Python 3.14)

```powershell
py -3.14 -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt
.venv\Scripts\python -m pytest
```

## Run

```powershell
.venv\Scripts\python src/run_profiling.py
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
