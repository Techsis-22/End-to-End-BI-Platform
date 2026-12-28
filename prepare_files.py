"""Split the source file into monthly files, the way a shop system would send them.

The source joins two exports, and both contain 1 to 9 December 2010. That overlap is kept on purpose
(December 2010 arrives as two files), so the platform has to find and skip the repeated invoices itself.

Before running: download online_retail_II.csv (link in the README) into the raw folder.
Run:            python prepare_files.py C:/Users/Public/retail-data
"""
import csv
import sys
from pathlib import Path

target = Path(sys.argv[1])
target.mkdir(parents=True, exist_ok=True)
files, export, last_day, count = {}, 1, "", 0

with open(Path(__file__).parent / "raw/online_retail_II.csv", encoding="utf-8", newline="") as source:
    reader = csv.reader(source)
    header = next(reader)
    for row in reader:
        day = row[4][:10]
        if day < last_day:  # the date jumps back once: this is where the second export starts
            export += 1
        last_day = day
        month = day[:7]
        name = f"sales_{month}_export{export}.csv" if month == "2010-12" else f"sales_{month}.csv"
        if name not in files:
            files[name] = open(target / name, "w", encoding="utf-8", newline="")
            csv.writer(files[name], lineterminator="\n").writerow(header)
        csv.writer(files[name], lineterminator="\n").writerow([cell.replace("\n", " ") for cell in row])
        count += 1

for handle in files.values():
    handle.close()
print(f"{count:,} rows written to {len(files)} files, {export} exports found")
