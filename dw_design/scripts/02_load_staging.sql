-- =====================================================
-- 02_load_staging.sql
-- Imports the 9 CSV files into the staging using BULK INSERT.
-- =====================================================

USE Olist_Staging;

GO

DECLARE @path NVARCHAR(260) = N'C:\olist_data\';

DECLARE @sql NVARCHAR(MAX);

DECLARE @jobs TABLE (
  id INT IDENTITY(1, 1),
  tbl SYSNAME,
  file_name NVARCHAR(100),
  term1 NVARCHAR(10),
  term2 NVARCHAR(10)
);

-- term1 = first attempt, term2 = fallback ('' = default terminator, NULL = no fallback)
-- 0x0a = LF files; the CRLF files (reviews, translation) first use the default
INSERT INTO @jobs (tbl, file_name, term1, term2) VALUES
  ('stg_customers', 'olist_customers_dataset.csv', '0x0a', NULL),
  ('stg_sellers', 'olist_sellers_dataset.csv', '0x0a', NULL),
  ('stg_geolocation', 'olist_geolocation_dataset.csv', '0x0a', NULL),
  ('stg_orders', 'olist_orders_dataset.csv', '0x0a', NULL),
  ('stg_order_items', 'olist_order_items_dataset.csv', '0x0a', NULL),
  ('stg_order_payments', 'olist_order_payments_dataset.csv', '0x0a', NULL),
  ('stg_order_reviews', 'olist_order_reviews_dataset.csv', '', '0x0a'),
  ('stg_products', 'olist_products_dataset.csv', '0x0a', NULL),
  ('stg_category_translation', 'product_category_name_translation.csv', '', '0x0a');

DECLARE @i INT = 1;

DECLARE @n INT = (SELECT COUNT(*) FROM @jobs);

DECLARE @attempt INT;

DECLARE @ok BIT;

DECLARE @term NVARCHAR(10);

DECLARE @rowterm NVARCHAR(100);

DECLARE @tbl SYSNAME;

WHILE @i <= @n
BEGIN
  SET @attempt = 1;

  SET @ok = 0;

  WHILE @ok = 0 AND @attempt <= 2
  BEGIN
    SELECT
      @tbl = tbl,
      @term = CASE WHEN @attempt = 1 THEN term1 ELSE term2 END
    FROM @jobs
    WHERE id = @i;

    IF @term IS NULL BREAK;

    SET @rowterm = CASE
      WHEN @term = N'' THEN N''
      ELSE N', ROWTERMINATOR = ''' + @term + N''''
    END;

    SELECT @sql =
      N'TRUNCATE TABLE dbo.' + tbl + N'; '
      + N'BULK INSERT dbo.' + tbl
      + N' FROM ''' + @path + file_name + N''''
      + N' WITH (FORMAT = ''CSV'', FIELDQUOTE = ''"'', FIRSTROW = 2,'
      + N' CODEPAGE = ''65001''' + @rowterm + N', TABLOCK);'
    FROM @jobs
    WHERE id = @i;

    BEGIN TRY
      EXEC sys.sp_executesql @sql;

      SET @ok = 1;

      PRINT 'OK: ' + @tbl + ' (row terminator: ' + CASE WHEN @term = N'' THEN N'default' ELSE @term END + ')';
    END TRY
    BEGIN CATCH
      PRINT 'FAILED: ' + @tbl + ' (row terminator: ' + CASE WHEN @term = N'' THEN N'default' ELSE @term END + ') - ' + ERROR_MESSAGE();
    END CATCH;

    SET @attempt += 1;
  END;

  SET @i += 1;
END;

GO

-- If the fallback 0x0a was used on a CRLF file, remove the leftover carriage return
UPDATE dbo.stg_order_reviews
SET review_answer_timestamp = REPLACE(review_answer_timestamp, CHAR(13), '')
WHERE review_answer_timestamp LIKE '%' + CHAR(13) + '%';

UPDATE dbo.stg_category_translation
SET product_category_name_english = REPLACE(product_category_name_english, CHAR(13), '')
WHERE product_category_name_english LIKE '%' + CHAR(13) + '%';

GO

-- Quick check (expected: 99441, 3095, 1000163, 99441, 112650, 103886, 99224, 32951, 71)
SELECT 'stg_customers' AS table_name, COUNT(*) AS row_count FROM dbo.stg_customers
UNION ALL SELECT 'stg_sellers', COUNT(*) FROM dbo.stg_sellers
UNION ALL SELECT 'stg_geolocation', COUNT(*) FROM dbo.stg_geolocation
UNION ALL SELECT 'stg_orders', COUNT(*) FROM dbo.stg_orders
UNION ALL SELECT 'stg_order_items', COUNT(*) FROM dbo.stg_order_items
UNION ALL SELECT 'stg_order_payments', COUNT(*) FROM dbo.stg_order_payments
UNION ALL SELECT 'stg_order_reviews', COUNT(*) FROM dbo.stg_order_reviews
UNION ALL SELECT 'stg_products', COUNT(*) FROM dbo.stg_products
UNION ALL SELECT 'stg_category_translation', COUNT(*) FROM dbo.stg_category_translation;

GO
