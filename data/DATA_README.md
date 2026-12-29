# Simulated FMCG distributor data, 2025

**This data is simulated.** The company, distributors, people and transactions are invented. Say so wherever you publish the project.

All amounts are in Kenya shillings and include VAT. The period is 1 January to 31 December 2025. Payments made after 31 December are not included.

| File | One row is | Notes |
|---|---|---|
| products.csv | a product | unit_cost is per case |
| price_list.csv | a price from a start date | the latest price on or before the invoice date applies |
| distributors.csv | a customer | includes credit days and approved discount |
| sales_invoices.csv | an invoice line | line_total = quantity x unit price, less discount |
| deliveries.csv | a delivered product line | deliveries follow invoices by 1 to 3 days |
| credit_notes.csv | a credit given to a customer | linked to an invoice |
| mpesa_payments.csv | an M-Pesa receipt | account_reference is typed by the customer |
| bank_payments.csv | a bank receipt | invoice number is inside the narration |
| monthly_targets.csv | a distributor's target for a month | |

Business rules
- The sales system changed in September 2025, and so did its date format to day/month/year.
- A customer may pay one invoice in two parts.
- An invoice is overdue when its date plus credit_days has passed. The reporting date is 31 December 2025.
