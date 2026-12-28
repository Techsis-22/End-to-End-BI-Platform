"""Load every new file, then run the quality tests. Run it again at any time: files already loaded are skipped.

First time only: run the four scripts in the sql folder, in order.
Run:             python run_platform.py C:/Users/Public/retail-data
"""
import sys
from pathlib import Path

import pyodbc

folder = Path(sys.argv[1]).resolve()
link = pyodbc.connect(r"Driver={ODBC Driver 18 for SQL Server};Server=localhost\SQLEXPRESS;Database=Retail_BI_Platform;"
                      "Trusted_Connection=yes;TrustServerCertificate=yes", autocommit=True)
run = link.cursor()
done = {row.file_name for row in run.execute("SELECT file_name FROM etl.file_log WHERE status = 'Loaded'")}
new = [f.name for f in sorted(folder.glob("sales_*.csv")) if f.name not in done]
print(f"{len(done)} files already loaded, {len(new)} new")

for name in new:
    run.execute("EXEC etl.load_file @folder = ?, @file_name = ?", str(folder) + "\\", name)
    while run.nextset():
        pass
    log = run.execute("SELECT TOP 1 * FROM etl.file_log WHERE file_name = ? ORDER BY file_id DESC", name).fetchone()
    print(f"{name:32} {log.status:7} read {log.rows_read or 0:>7,}  loaded {log.rows_loaded or 0:>7,}  refused {log.rows_rejected or 0:>5,}  repeated {log.rows_repeated or 0:>6,}  {log.message or ''}")

failed = 0
print("\nQuality tests")
for test in run.execute("EXEC etl.run_tests").fetchall():
    print(f"  {test.result}  {test.test_name} ({test.problems} problems)")
    failed += test.result == "Fail"
sys.exit(1 if failed else 0)
