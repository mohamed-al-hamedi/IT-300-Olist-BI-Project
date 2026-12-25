-- =====================================================
-- 07_load_dimensions.sql
-- Loads the five remaining dimension tables: Customer, Seller, Date, Product and Payment.
-- =====================================================

USE Olist_DW;

GO

SET NOCOUNT ON;

SET XACT_ABORT ON;

BEGIN TRY
  BEGIN TRANSACTION;

  -- Fact rows reference the dimensions, so clear the fact first
  IF OBJECT_ID(N'dbo.Fact_Sales', N'U') IS NOT NULL
    DELETE FROM dbo.Fact_Sales;

  DELETE FROM dbo.Dim_Customer WHERE customer_key <> -1;

  DBCC CHECKIDENT ('dbo.Dim_Customer', RESEED, 0) WITH NO_INFOMSGS;

  INSERT INTO dbo.Dim_Customer (
    customer_id, customer_unique_id, zip_code_prefix, city, state
  )
  SELECT
    CAST(LTRIM(RTRIM(customer_id)) AS VARCHAR(50)) AS customer_id,
    CAST(LTRIM(RTRIM(customer_unique_id)) AS VARCHAR(50)) AS customer_unique_id,
    CAST(RIGHT('00000' + LTRIM(RTRIM(customer_zip_code_prefix)), 5) AS CHAR(5)) AS zip_code_prefix,
    CAST(LOWER(LTRIM(RTRIM(customer_city))) AS NVARCHAR(100)) AS city,
    CAST(UPPER(LTRIM(RTRIM(customer_state))) AS CHAR(2)) AS state
  FROM Olist_Staging.dbo.stg_customers
  WHERE NULLIF(LTRIM(RTRIM(customer_id)), '') IS NOT NULL
    AND NULLIF(LTRIM(RTRIM(customer_unique_id)), '') IS NOT NULL;

  DELETE FROM dbo.Dim_Seller WHERE seller_key <> -1;

  DBCC CHECKIDENT ('dbo.Dim_Seller', RESEED, 0) WITH NO_INFOMSGS;

  ;WITH s AS (
    SELECT
      LTRIM(RTRIM(seller_id)) AS seller_id,
      RIGHT('00000' + LTRIM(RTRIM(seller_zip_code_prefix)), 5) AS zip_code_prefix,
      REPLACE(REPLACE(LOWER(LTRIM(RTRIM(seller_city))), NCHAR(180), N''''), NCHAR(92), N'/') AS city_raw,
      UPPER(LTRIM(RTRIM(seller_state))) AS state
    FROM Olist_Staging.dbo.stg_sellers
  ),
  cut AS (
    SELECT
      seller_id, zip_code_prefix, state,
      LTRIM(RTRIM(CASE
        WHEN CHARINDEX('/', city_raw) > 0 THEN LEFT(city_raw, CHARINDEX('/', city_raw) - 1)
        WHEN CHARINDEX(',', city_raw) > 0 THEN LEFT(city_raw, CHARINDEX(',', city_raw) - 1)
        WHEN CHARINDEX(' - ', city_raw) > 0 THEN LEFT(city_raw, CHARINDEX(' - ', city_raw) - 1)
        ELSE city_raw
      END)) AS city
    FROM s
  )
  INSERT INTO dbo.Dim_Seller (
    seller_id, zip_code_prefix, city, state
  )
  SELECT
    CAST(seller_id AS VARCHAR(50)) AS seller_id,
    CAST(zip_code_prefix AS CHAR(5)) AS zip_code_prefix,
    CAST(CASE
      WHEN city IN (N'sp') THEN N'sao paulo'
      WHEN city IN (N'sbc') THEN N'sao bernardo do campo'
      WHEN city IN (N'', N'04482255', N'vendas@creditparts.com.br') THEN N'unknown'
      ELSE city
    END AS NVARCHAR(100)) AS city,
    CAST(CASE WHEN LEN(state) = 2 THEN state ELSE 'XX' END AS CHAR(2)) AS state
  FROM cut
  WHERE NULLIF(seller_id, '') IS NOT NULL;

  DELETE FROM dbo.Dim_Product WHERE product_key <> -1;

  DBCC CHECKIDENT ('dbo.Dim_Product', RESEED, 0) WITH NO_INFOMSGS;

  INSERT INTO dbo.Dim_Product (
    product_id, product_category_name, product_category_name_english,
    product_name_length, product_description_length, product_photos_qty,
    product_weight_g, product_length_cm, product_height_cm, product_width_cm
  )
  SELECT
    CAST(LTRIM(RTRIM(p.product_id)) AS VARCHAR(50)) AS product_id,
    CAST(NULLIF(LTRIM(RTRIM(p.product_category_name)), '') AS NVARCHAR(100)) AS product_category_name,
    CAST(COALESCE(
      NULLIF(LTRIM(RTRIM(t.product_category_name_english)), ''),
      NULLIF(LTRIM(RTRIM(p.product_category_name)), ''),
      'Unknown'
    ) AS NVARCHAR(100)) AS product_category_name_english,
    TRY_CONVERT(INT, p.product_name_lenght) AS product_name_length,
    TRY_CONVERT(INT, p.product_description_lenght) AS product_description_length,
    TRY_CONVERT(INT, p.product_photos_qty) AS product_photos_qty,
    TRY_CONVERT(DECIMAL(12,2), p.product_weight_g) AS product_weight_g,
    TRY_CONVERT(DECIMAL(12,2), p.product_length_cm) AS product_length_cm,
    TRY_CONVERT(DECIMAL(12,2), p.product_height_cm) AS product_height_cm,
    TRY_CONVERT(DECIMAL(12,2), p.product_width_cm) AS product_width_cm
  FROM Olist_Staging.dbo.stg_products AS p
  LEFT JOIN Olist_Staging.dbo.stg_category_translation AS t
    ON LTRIM(RTRIM(t.product_category_name)) = LTRIM(RTRIM(p.product_category_name))
  WHERE NULLIF(LTRIM(RTRIM(p.product_id)), '') IS NOT NULL;

  DELETE FROM dbo.Dim_Payment WHERE payment_key <> -1;

  DBCC CHECKIDENT ('dbo.Dim_Payment', RESEED, 0) WITH NO_INFOMSGS;

  INSERT INTO dbo.Dim_Payment (
    payment_type, payment_installments
  )
  SELECT DISTINCT
    CAST(COALESCE(NULLIF(LOWER(LTRIM(RTRIM(payment_type))), ''), 'unknown') AS VARCHAR(30)) AS payment_type,
    COALESCE(TRY_CONVERT(INT, payment_installments), 0) AS payment_installments
  FROM Olist_Staging.dbo.stg_order_payments;

  DELETE FROM dbo.Dim_Date WHERE date_key <> -1;

  DBCC CHECKIDENT ('dbo.Dim_Date', RESEED, 0) WITH NO_INFOMSGS;

  ;WITH bounds AS (
    SELECT
      MIN(TRY_CONVERT(DATE, order_purchase_timestamp)) AS min_date,
      MAX(TRY_CONVERT(DATE, order_purchase_timestamp)) AS max_date
    FROM Olist_Staging.dbo.stg_orders
  ),
  numbers AS (
    SELECT TOP (5000) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS n
    FROM sys.all_objects AS a
    CROSS JOIN sys.all_objects AS b
  ),
  dates AS (
    SELECT DATEADD(DAY, n.n, b.min_date) AS d
    FROM bounds AS b
    INNER JOIN numbers AS n ON n.n <= DATEDIFF(DAY, b.min_date, b.max_date)
  )
  INSERT INTO dbo.Dim_Date (
    calendar_date, day_number, day_name, day_of_week, week_number,
    month_number, month_name, quarter_number, year_number, is_weekend
  )
  SELECT
    d AS calendar_date,
    CAST(DAY(d) AS TINYINT) AS day_number,
    CAST(FORMAT(d, 'dddd', 'en-US') AS NVARCHAR(20)) AS day_name,
    CAST(DATEDIFF(DAY, '19000101', d) % 7 + 1 AS TINYINT) AS day_of_week,
    CAST(DATEPART(ISO_WEEK, d) AS TINYINT) AS week_number,
    CAST(MONTH(d) AS TINYINT) AS month_number,
    CAST(FORMAT(d, 'MMMM', 'en-US') AS NVARCHAR(20)) AS month_name,
    CAST(DATEPART(QUARTER, d) AS TINYINT) AS quarter_number,
    CAST(YEAR(d) AS SMALLINT) AS year_number,
    CAST(CASE WHEN DATEDIFF(DAY, '19000101', d) % 7 >= 5 THEN 1 ELSE 0 END AS BIT) AS is_weekend
  FROM dates
  ORDER BY d;

  COMMIT TRANSACTION;
END TRY
BEGIN CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

  THROW;
END CATCH;

GO

SELECT 'Dim_Customer' AS dimension_name, COUNT(*) AS total_rows FROM dbo.Dim_Customer
UNION ALL SELECT 'Dim_Seller' AS dimension_name, COUNT(*) AS total_rows FROM dbo.Dim_Seller
UNION ALL SELECT 'Dim_Product' AS dimension_name, COUNT(*) AS total_rows FROM dbo.Dim_Product
UNION ALL SELECT 'Dim_Payment' AS dimension_name, COUNT(*) AS total_rows FROM dbo.Dim_Payment
UNION ALL SELECT 'Dim_Date' AS dimension_name, COUNT(*) AS total_rows FROM dbo.Dim_Date;

GO
