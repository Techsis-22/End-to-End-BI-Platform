-- Step 2: the procedure that loads one file
-- It is safe to run twice: a file that was already loaded is skipped, and so is any invoice that arrived in an earlier file.
-- If anything goes wrong, nothing from that file is kept and the error is written to the log.
USE Retail_BI_Platform;
GO
CREATE OR ALTER PROCEDURE etl.load_file @folder NVARCHAR(300), @file_name NVARCHAR(200) AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF EXISTS (SELECT 1 FROM etl.file_log WHERE file_name = @file_name AND status = 'Loaded') RETURN;

    DECLARE @file_id INT, @start DATETIME2 = SYSDATETIME(), @read INT, @loaded INT, @rejected INT, @repeated INT, @sql NVARCHAR(MAX);
    INSERT INTO etl.file_log (file_name) VALUES (@file_name);
    SET @file_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Read the file into the waiting room
        TRUNCATE TABLE staging.sales;
        SET @sql = N'BULK INSERT staging.sales FROM ''' + REPLACE(@folder + @file_name, '''', '''''') + N''' WITH (FORMAT = ''CSV'', FIRSTROW = 2, CODEPAGE = ''65001'', ROWTERMINATOR = ''0x0a'', TABLOCK);';
        EXEC (@sql);
        SELECT @read = COUNT(*) FROM staging.sales;

        -- 2. Decide what happens to each row. The first rule that fits wins
        SELECT TRIM(s.invoice) AS invoice, UPPER(TRIM(s.stock_code)) AS stock_code, NULLIF(TRIM(s.description), '') AS description, s.quantity AS quantity_text, s.price AS price_text,
            TRY_CAST(s.quantity AS INT) AS quantity, TRY_CAST(s.price AS DECIMAL(12,3)) AS price, TRY_CAST(s.invoice_date AS DATETIME2(0)) AS sold_at,
            COALESCE(CAST(TRY_CAST(NULLIF(s.customer_id, '') AS DECIMAL(12,1)) AS INT), 0) AS customer_no, TRIM(s.country) AS country,
            CASE WHEN i.invoice IS NOT NULL THEN 'Repeated'
                 WHEN TRY_CAST(s.quantity AS INT) IS NULL OR TRY_CAST(s.price AS DECIMAL(12,3)) IS NULL OR TRY_CAST(s.invoice_date AS DATETIME2(0)) IS NULL THEN 'Unreadable number or date'
                 WHEN s.stock_code NOT LIKE '[0-9][0-9][0-9][0-9][0-9]%' AND s.stock_code NOT LIKE 'DCGS%' AND s.stock_code NOT LIKE 'SP1%' AND s.stock_code <> 'PADS' THEN 'Not a product (postage, fee, voucher or adjustment)'
                 WHEN TRY_CAST(s.price AS DECIMAL(12,3)) <= 0 THEN 'No price (stock correction or free item)'
                 WHEN s.invoice LIKE 'C%' AND TRY_CAST(s.quantity AS INT) > 0 THEN 'Cancelled invoice with a positive quantity'
                 ELSE 'Load' END AS decision
        INTO #rows
        FROM staging.sales s LEFT JOIN etl.loaded_invoices i ON i.invoice = TRIM(s.invoice);

        INSERT INTO etl.rejected_rows (file_id, reason, invoice, stock_code, description, quantity, price)
        SELECT @file_id, decision, invoice, stock_code, description, quantity_text, price_text FROM #rows WHERE decision NOT IN ('Load', 'Repeated');
        SET @rejected = @@ROWCOUNT;

        -- 3. Update the dimensions. A product keeps its most recent description
        WITH latest AS (SELECT stock_code, description, ROW_NUMBER() OVER (PARTITION BY stock_code ORDER BY CASE WHEN description IS NULL THEN 1 ELSE 0 END, sold_at DESC, description) AS n FROM #rows WHERE decision = 'Load')
        MERGE warehouse.dim_product AS t USING (SELECT stock_code, description FROM latest WHERE n = 1) AS s ON t.stock_code = s.stock_code
        WHEN MATCHED AND s.description IS NOT NULL AND s.description <> t.product THEN UPDATE SET product = s.description
        WHEN NOT MATCHED THEN INSERT (stock_code, product) VALUES (s.stock_code, COALESCE(s.description, 'No description'));

        INSERT INTO warehouse.dim_customer (customer_id, first_order)
        SELECT r.customer_no, MIN(CAST(r.sold_at AS DATE)) FROM #rows r
        WHERE r.decision = 'Load' AND r.customer_no > 0 AND NOT EXISTS (SELECT 1 FROM warehouse.dim_customer c WHERE c.customer_id = CAST(r.customer_no AS VARCHAR(20))) GROUP BY r.customer_no;

        INSERT INTO warehouse.dim_country (country) SELECT DISTINCT country FROM #rows WHERE decision = 'Load' EXCEPT SELECT country FROM warehouse.dim_country;

        -- 4. Load the sales
        INSERT INTO warehouse.fact_sales (file_id, date_key, product_key, customer_key, country_key, invoice, line_type, quantity, price)
        SELECT @file_id, CONVERT(INT, CONVERT(CHAR(8), r.sold_at, 112)), p.product_key, c.customer_key, k.country_key, r.invoice, CASE WHEN r.quantity < 0 THEN 'Return' ELSE 'Sale' END, r.quantity, r.price
        FROM #rows r JOIN warehouse.dim_product p ON p.stock_code = r.stock_code JOIN warehouse.dim_country k ON k.country = r.country
            JOIN warehouse.dim_customer c ON c.customer_id = CASE WHEN r.customer_no > 0 THEN CAST(r.customer_no AS VARCHAR(20)) ELSE 'Not recorded' END
        WHERE r.decision = 'Load';
        SET @loaded = @@ROWCOUNT;

        INSERT INTO etl.loaded_invoices (invoice, file_id) SELECT DISTINCT invoice, @file_id FROM #rows WHERE decision <> 'Repeated';
        SELECT @repeated = COUNT(*) FROM #rows WHERE decision = 'Repeated';

        -- 5. Every row must be accounted for, or nothing is kept
        IF @read <> @loaded + @rejected + @repeated THROW 50001, 'Row counts do not add up', 1;
        IF @read = 0 THROW 50002, 'The file is empty', 1;

        UPDATE etl.file_log SET status = 'Loaded', rows_read = @read, rows_loaded = @loaded, rows_rejected = @rejected, rows_repeated = @repeated, seconds = DATEDIFF(MILLISECOND, @start, SYSDATETIME()) / 1000.0 WHERE file_id = @file_id;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        UPDATE etl.file_log SET status = 'Failed', message = LEFT(ERROR_MESSAGE(), 1000), seconds = DATEDIFF(MILLISECOND, @start, SYSDATETIME()) / 1000.0 WHERE file_id = @file_id;
    END CATCH
END;
GO
