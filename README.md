# End-to-End BI Platform for an Online Gift Shop

**From raw files to a trusted dashboard, with every row accounted for.** This project loads two years of real sales, over a million rows, into a SQL Server warehouse. It checks and logs every file, then feeds a three-page Power BI report.

**Tools:** SQL Server (T-SQL, stored procedures), Python, Power BI, DAX

![Sales page](sales.png)

## How the platform works

```mermaid
flowchart LR
    A[Monthly CSV files] --> B[Staging<br/>one file at a time]
    B --> C{Check each row}
    C -->|good| D[Warehouse<br/>star schema]
    C -->|not a real sale| E[Refused rows<br/>with a reason]
    C -->|already arrived| F[Skipped and counted]
    D --> G[8 quality tests]
    G --> H[Report views]
    H --> I[Power BI]
```

| Part | File | What it does |
|---|---|---|
| Prepare | [`prepare_files.py`](prepare_files.py) | Splits the source into 26 files, the way a shop system would send them |
| Create | [`sql/01_create.sql`](sql/01_create.sql) | Builds the database, a star schema and the log tables |
| Load | [`sql/02_load_procedure.sql`](sql/02_load_procedure.sql) | Loads one file: sorts good rows from bad, updates the dimensions, adds the sales |
| Test | [`sql/03_quality_tests.sql`](sql/03_quality_tests.sql) | Runs 8 tests after every load |
| Report | [`sql/04_report_views.sql`](sql/04_report_views.sql) | Views that Power BI reads |
| Run | [`run_platform.py`](run_platform.py) | Finds new files, loads them in order and prints the test results |

## The problem it caught

The source joins two exports, and both contain 1 to 9 December 2010. The platform noticed that those invoices had already arrived and skipped all 22,523 repeated rows. Without that check, sales would have been overstated by £402,364.

![Platform health page](platform-health.png)

## How I tested it

- **Run twice:** the second run loads nothing, so no sale is counted twice.
- **Damaged files:** I gave it a file with a missing column and a file with an impossible date. Both were refused, the error was logged, and nothing from them was kept.
- **Separate calculation:** I worked out net sales again in Python straight from the source file. Both gave £18,981,261.50.
- **Quality tests:** all 8 pass.

## What the report shows

- **Sales climb from September to November in both years.** November 2011 was the best month, at £1.43 million.
- **85% of net sales come from the UK.** Ireland and the Netherlands are the largest markets outside it.
- **3.7% of sales value is returned.** Two huge returns, of 80,995 and 74,215 items, make up a third of that value.

![Products and returns page](products-and-returns.png)

## What I would recommend

1. **Build stock and staffing up before September,** when the busy season starts.
2. **Confirm very large orders with the customer before they are processed.** Two unusual orders caused £245,653 of returns.
3. **Ask customers to sign in or leave a number.** Many sales have no customer recorded, which hides repeat buying.

## Limits

- The data covers 1 December 2009 to 9 December 2011, so the last month is incomplete.
- 11,786 rows were refused: postage, fees, vouchers, corrections and items without a price. They are kept in a table with the reason, and are not counted as sales.
- Some invoices contain the same line twice. They were kept, because a customer can buy the same item twice.
- It runs on one computer when started by hand. A company would run it on a schedule and send an alert when a test fails.

## Files

- [`bi-platform.pbix`](bi-platform.pbix): the Power BI report
- [`bi-platform.pdf`](bi-platform.pdf): all three pages as a PDF
- [`sql`](sql): the database scripts
- [`prepare_files.py`](prepare_files.py) and [`run_platform.py`](run_platform.py): the Python scripts

To run it: download the source file into a folder called `raw`, run `prepare_files.py`, run the four SQL scripts in order, then run `run_platform.py`.

## Data source

[Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii) by Daqing Chen, UCI Machine Learning Repository, licence CC BY 4.0. I used the CSV copy on [Kaggle](https://www.kaggle.com/datasets/mashlyn/online-retail-ii-uci), downloaded 28 December 2026.
