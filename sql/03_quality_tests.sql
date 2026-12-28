-- Step 3: tests that run after every load. Each one counts problems, so 0 means it passed
USE Retail_BI_Platform;
GO
CREATE OR ALTER PROCEDURE etl.run_tests AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @now DATETIME2(0) = SYSDATETIME();
    INSERT INTO etl.test_results (run_at, test_name, problems)
    SELECT @now, 'Every row read was loaded, refused or skipped', COUNT(*) FROM etl.file_log WHERE status = 'Loaded' AND rows_read <> rows_loaded + rows_rejected + rows_repeated
    UNION ALL SELECT @now, 'The log matches the sales table', ABS((SELECT COUNT(*) FROM warehouse.fact_sales) - (SELECT SUM(rows_loaded) FROM etl.file_log WHERE status = 'Loaded'))
    UNION ALL SELECT @now, 'No invoice came from two files', COUNT(*) FROM (SELECT invoice FROM warehouse.fact_sales GROUP BY invoice HAVING COUNT(DISTINCT file_id) > 1) x
    UNION ALL SELECT @now, 'No file was loaded twice', COUNT(*) FROM (SELECT file_name FROM etl.file_log WHERE status = 'Loaded' GROUP BY file_name HAVING COUNT(*) > 1) x
    UNION ALL SELECT @now, 'Sales are positive and returns are negative', COUNT(*) FROM warehouse.fact_sales WHERE (line_type = 'Sale' AND amount < 0) OR (line_type = 'Return' AND amount > 0)
    UNION ALL SELECT @now, 'Every price is above zero', COUNT(*) FROM warehouse.fact_sales WHERE price <= 0
    UNION ALL SELECT @now, 'No month is missing', DATEDIFF(MONTH, MIN(d.month_start), MAX(d.month_start)) + 1 - COUNT(DISTINCT d.month_start) FROM warehouse.fact_sales f JOIN warehouse.dim_date d ON d.date_key = f.date_key
    UNION ALL SELECT @now, 'No file is still failing', COUNT(DISTINCT file_name) FROM etl.file_log f WHERE status <> 'Loaded' AND NOT EXISTS (SELECT 1 FROM etl.file_log g WHERE g.file_name = f.file_name AND g.status = 'Loaded');
    SELECT test_name, problems, result FROM etl.test_results WHERE run_at = @now;
END;
GO
