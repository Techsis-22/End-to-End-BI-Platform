-- Step 1: create the database, its four areas and the tables
--   etl       the control room: which files were loaded, what was refused, test results
--   staging   a waiting room for one file at a time, all text
--   warehouse the clean star schema: one fact table with dimensions around it
--   report    views that Power BI reads
IF DB_ID('Retail_BI_Platform') IS NULL CREATE DATABASE Retail_BI_Platform;
GO
ALTER DATABASE Retail_BI_Platform SET RECOVERY SIMPLE;
GO
USE Retail_BI_Platform;
GO
IF SCHEMA_ID('etl') IS NULL EXEC ('CREATE SCHEMA etl');
IF SCHEMA_ID('staging') IS NULL EXEC ('CREATE SCHEMA staging');
IF SCHEMA_ID('warehouse') IS NULL EXEC ('CREATE SCHEMA warehouse');
IF SCHEMA_ID('report') IS NULL EXEC ('CREATE SCHEMA report');
GO
DROP TABLE IF EXISTS warehouse.fact_sales, etl.rejected_rows, etl.loaded_invoices, etl.test_results, etl.file_log, staging.sales,
    warehouse.dim_date, warehouse.dim_product, warehouse.dim_customer, warehouse.dim_country;
GO
CREATE TABLE staging.sales (invoice NVARCHAR(100), stock_code NVARCHAR(100), description NVARCHAR(400), quantity NVARCHAR(100),
    invoice_date NVARCHAR(100), price NVARCHAR(100), customer_id NVARCHAR(100), country NVARCHAR(100));

CREATE TABLE etl.file_log (file_id INT IDENTITY PRIMARY KEY, file_name NVARCHAR(200) NOT NULL, started_at DATETIME2(0) NOT NULL DEFAULT SYSDATETIME(), seconds DECIMAL(8,1) NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Running', rows_read INT NULL, rows_loaded INT NULL, rows_rejected INT NULL, rows_repeated INT NULL, message NVARCHAR(1000) NULL);
CREATE TABLE etl.loaded_invoices (invoice VARCHAR(20) PRIMARY KEY, file_id INT NOT NULL REFERENCES etl.file_log (file_id));
CREATE TABLE etl.rejected_rows (file_id INT NOT NULL REFERENCES etl.file_log (file_id), reason VARCHAR(60) NOT NULL, invoice NVARCHAR(100), stock_code NVARCHAR(100),
    description NVARCHAR(400), quantity NVARCHAR(100), price NVARCHAR(100));
CREATE TABLE etl.test_results (run_at DATETIME2(0) NOT NULL, test_name VARCHAR(100) NOT NULL, problems INT NOT NULL, result AS CASE WHEN problems = 0 THEN 'Pass' ELSE 'Fail' END);

CREATE TABLE warehouse.dim_date (date_key INT PRIMARY KEY, [date] DATE NOT NULL UNIQUE, [year] INT NOT NULL, month_start DATE NOT NULL, weekday_name VARCHAR(10) NOT NULL, weekday_no TINYINT NOT NULL);
CREATE TABLE warehouse.dim_product (product_key INT IDENTITY PRIMARY KEY, stock_code VARCHAR(20) NOT NULL UNIQUE, product NVARCHAR(400) NOT NULL);
CREATE TABLE warehouse.dim_customer (customer_key INT IDENTITY(0,1) PRIMARY KEY, customer_id VARCHAR(20) NOT NULL UNIQUE, first_order DATE NULL);
CREATE TABLE warehouse.dim_country (country_key INT IDENTITY PRIMARY KEY, country NVARCHAR(100) NOT NULL UNIQUE);
CREATE TABLE warehouse.fact_sales (file_id INT NOT NULL REFERENCES etl.file_log (file_id), date_key INT NOT NULL REFERENCES warehouse.dim_date (date_key),
    product_key INT NOT NULL REFERENCES warehouse.dim_product (product_key), customer_key INT NOT NULL REFERENCES warehouse.dim_customer (customer_key),
    country_key INT NOT NULL REFERENCES warehouse.dim_country (country_key), invoice VARCHAR(20) NOT NULL, line_type VARCHAR(10) NOT NULL,
    quantity INT NOT NULL, price DECIMAL(12,3) NOT NULL, amount AS CAST(quantity * price AS DECIMAL(14,2)) PERSISTED);
GO
INSERT INTO warehouse.dim_customer (customer_id) VALUES ('Not recorded');   -- key 0 is for sales with no customer number
WITH days AS (SELECT CAST('2009-12-01' AS DATE) AS d UNION ALL SELECT DATEADD(DAY, 1, d) FROM days WHERE d < '2011-12-31')
INSERT INTO warehouse.dim_date
SELECT CONVERT(INT, CONVERT(CHAR(8), d, 112)), d, YEAR(d), DATEFROMPARTS(YEAR(d), MONTH(d), 1), DATENAME(WEEKDAY, d), DATEDIFF(DAY, '19000101', d) % 7 + 1
FROM days OPTION (MAXRECURSION 0);
GO
