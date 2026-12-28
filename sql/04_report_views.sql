-- Step 4: views for Power BI. Reports never read the warehouse tables directly, so the tables can change without breaking a report
USE Retail_BI_Platform;
GO
CREATE OR ALTER VIEW report.dates AS SELECT date_key, [date], [year], month_start, weekday_name, weekday_no FROM warehouse.dim_date WHERE [date] <= (SELECT MAX(d.[date]) FROM warehouse.fact_sales f JOIN warehouse.dim_date d ON d.date_key = f.date_key);
GO
CREATE OR ALTER VIEW report.products AS SELECT product_key, stock_code, product FROM warehouse.dim_product;
GO
CREATE OR ALTER VIEW report.countries AS SELECT country_key, CASE country WHEN 'EIRE' THEN N'Ireland' ELSE country END AS country FROM warehouse.dim_country;
GO
CREATE OR ALTER VIEW report.sales AS SELECT date_key, product_key, customer_key, country_key, invoice, line_type, quantity, amount FROM warehouse.fact_sales;
GO
CREATE OR ALTER VIEW report.files AS SELECT file_id, file_name, CAST(SUBSTRING(file_name, 7, 7) + '-01' AS DATE) AS file_month, status, rows_read, rows_loaded, rows_rejected, rows_repeated, seconds FROM etl.file_log WHERE file_name LIKE 'sales[_]20%';
GO
CREATE OR ALTER VIEW report.rejected AS SELECT reason, COUNT(*) AS row_count FROM etl.rejected_rows GROUP BY reason;
GO
CREATE OR ALTER VIEW report.tests AS SELECT test_name, problems, result FROM etl.test_results WHERE run_at = (SELECT MAX(run_at) FROM etl.test_results);
GO
