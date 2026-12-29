# Answer key check (stage 9)

The data is simulated, so the errors were planted and could be checked against a key. This file is written by `src/compare_with_key.py`. The key itself is not in this repository.

## Records found, before and after one fix

| error_type | in_key | found_before | found_after | wrong_before | wrong_after | kes_difference_after |
|---|---|---|---|---|---|---|
| Badly typed payment reference | 120 | 120 | 120 | 0 | 0 | 0.0 |
| Customer paid twice | 15 | 15 | 15 | 0 | 0 | 0.0 |
| Delivered but never invoiced | 12 | 12 | 12 | 0 | 0 | 0.0 |
| Discount above approved rate | 40 | 40 | 40 | 0 | 0 | 0.0 |
| Exact duplicate row in sales export | 60 | 60 | 60 | 0 | 0 | 0.0 |
| Invoice entered twice under a new number | 18 | 18 | 18 | 0 | 0 | 0.0 |
| Line total arithmetic error | 20 | 20 | 20 | 0 | 0 | 0.0 |
| Missing payment reference | 40 | 39 | 39 | 0 | 0 | 0.0 |
| Missing quantity | 15 | 15 | 15 | 0 | 0 | 0.0 |
| Old invoice never paid | 28 | 0 | 28 | 0 | 0 | 0.0 |
| Old price used | 45 | 45 | 45 | 0 | 0 | 0.0 |
| Reversed M-Pesa payment | 10 | 10 | 10 | 0 | 0 | 0.0 |
| Same M-Pesa transaction exported twice | 25 | 25 | 25 | 0 | 0 | 0.0 |
| Short delivery, no credit note | 35 | 35 | 35 | 0 | 0 | 0.0 |
| Unexplained underpayment | 30 | 30 | 30 | 0 | 0 | 0.0 |

**The fix:** invoices more than 90 days overdue with no payment were in the ageing report but not in the exceptions table. They now have their own exception type. No total changed.

**Not fixed:** one payment with no reference is still on the review list. It equals 60% of an invoice, which suggests a part payment, but the data alone cannot prove it.

**Exceptions the key does not list:** these are not planted errors. The first follows from line totals that were too high, and the other two need a person to confirm them.

| exception_type | exceptions | kes |
|---|---|---|
| Customer paid an overcharge | 6 | 54,482.22 |
| Invoiced at year-end, not yet delivered | 33 | 4,674,458.80 |
| Payment not matched | 1 | 37,819.50 |

## Control totals

| total | key_kes | our_kes | difference |
|---|---|---|---|
| Net sales | 374,688,460.06 | 374,308,957.14 | -379,502.92 |
| Valid receipts | 313,807,643.33 | 313,807,643.33 | 0.00 |
| Net sales less valid receipts | 60,880,816.73 | 60,501,313.81 | -379,502.92 |

The difference is a choice, not an error. We also deduct short deliveries with no credit note and line totals that were too high. The key deducts only credit notes that were issued.

| exception_type | effect_on_our_net_sales |
|---|---|
| Line total too high | -55,363.82 |
| Short delivery not credited | -324,139.10 |

## Limits

A high score here does not promise the same result on real data. Planted errors follow neat patterns, and real records are messier.
