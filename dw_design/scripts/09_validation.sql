-- =====================================================
-- 09_validation.sql
-- Validates the Data Warehouse by checking row counts, totals, Unknown records, foreign keys and duplicates.
-- =====================================================

USE Olist_DW;

GO

SET NOCOUNT ON;

-- 1. Row counts: source vs loaded (Unknown rows excluded)
SELECT *, CASE WHEN source_rows = loaded_rows THEN 'PASS' ELSE 'FAIL' END AS result
FROM (
  SELECT 'Dim_Date' AS table_name,
    (SELECT DATEDIFF(DAY, MIN(TRY_CONVERT(DATE, order_purchase_timestamp)), MAX(TRY_CONVERT(DATE, order_purchase_timestamp))) + 1 FROM Olist_Staging.dbo.stg_orders) AS source_rows,
    (SELECT COUNT(*) FROM dbo.Dim_Date WHERE date_key <> -1) AS loaded_rows
  UNION ALL
  SELECT 'Dim_Customer' AS table_name,
    (SELECT COUNT(DISTINCT customer_id) FROM Olist_Staging.dbo.stg_customers) AS source_rows,
    (SELECT COUNT(*) FROM dbo.Dim_Customer WHERE customer_key <> -1) AS loaded_rows
  UNION ALL
  SELECT 'Dim_Seller' AS table_name,
    (SELECT COUNT(DISTINCT seller_id) FROM Olist_Staging.dbo.stg_sellers) AS source_rows,
    (SELECT COUNT(*) FROM dbo.Dim_Seller WHERE seller_key <> -1) AS loaded_rows
  UNION ALL
  SELECT 'Dim_Product' AS table_name,
    (SELECT COUNT(DISTINCT product_id) FROM Olist_Staging.dbo.stg_products) AS source_rows,
    (SELECT COUNT(*) FROM dbo.Dim_Product WHERE product_key <> -1) AS loaded_rows
  UNION ALL
  SELECT 'Dim_Payment' AS table_name,
    (SELECT COUNT(*) FROM (SELECT DISTINCT LOWER(LTRIM(RTRIM(payment_type))) AS t, TRY_CONVERT(INT, payment_installments) AS i FROM Olist_Staging.dbo.stg_order_payments) AS x) AS source_rows,
    (SELECT COUNT(*) FROM dbo.Dim_Payment WHERE payment_key <> -1) AS loaded_rows
  UNION ALL
  SELECT 'Dim_Geography' AS table_name,
    (SELECT COUNT(*) FROM (
      SELECT customer_zip_code_prefix AS zip FROM Olist_Staging.dbo.stg_customers
      UNION SELECT seller_zip_code_prefix FROM Olist_Staging.dbo.stg_sellers
      UNION SELECT geolocation_zip_code_prefix FROM Olist_Staging.dbo.stg_geolocation
    ) AS z) AS source_rows,
    (SELECT COUNT(*) FROM dbo.Dim_Geography WHERE geography_key <> -1) AS loaded_rows
  UNION ALL
  SELECT 'Fact_Sales',
    (SELECT COUNT(*) FROM Olist_Staging.dbo.stg_order_items),
    (SELECT COUNT(*) FROM dbo.Fact_Sales)
) AS r;

-- 2. Totals: source vs fact (payments only for orders that have items)
SELECT *, CASE WHEN source_total = fact_total THEN 'PASS' ELSE 'FAIL' END AS result
FROM (
  SELECT 'price' AS measure,
    (SELECT SUM(TRY_CONVERT(DECIMAL(14,2), price)) FROM Olist_Staging.dbo.stg_order_items) AS source_total,
    (SELECT SUM(price) FROM dbo.Fact_Sales) AS fact_total
  UNION ALL
  SELECT 'freight_value',
    (SELECT SUM(TRY_CONVERT(DECIMAL(14,2), freight_value)) FROM Olist_Staging.dbo.stg_order_items),
    (SELECT SUM(freight_value) FROM dbo.Fact_Sales)
  UNION ALL
  SELECT 'payment_value',
    (SELECT SUM(TRY_CONVERT(DECIMAL(14,2), p.payment_value))
     FROM Olist_Staging.dbo.stg_order_payments AS p
     WHERE EXISTS (SELECT 1 FROM Olist_Staging.dbo.stg_order_items AS i WHERE i.order_id = p.order_id)),
    (SELECT SUM(payment_value) FROM dbo.Fact_Sales)
) AS t;

-- 3. Unknown (-1) members: 1 per dimension
SELECT 'Dim_Date' AS dimension_name, COUNT(*) AS unknown_rows FROM dbo.Dim_Date WHERE date_key = -1
UNION ALL
SELECT 'Dim_Customer' AS dimension_name, COUNT(*) AS unknown_rows FROM dbo.Dim_Customer WHERE customer_key = -1
UNION ALL
SELECT 'Dim_Seller' AS dimension_name, COUNT(*) AS unknown_rows FROM dbo.Dim_Seller WHERE seller_key = -1
UNION ALL
SELECT 'Dim_Product' AS dimension_name, COUNT(*) AS unknown_rows FROM dbo.Dim_Product WHERE product_key = -1
UNION ALL
SELECT 'Dim_Payment' AS dimension_name, COUNT(*) AS unknown_rows FROM dbo.Dim_Payment WHERE payment_key = -1
UNION ALL
SELECT 'Dim_Geography' AS dimension_name, COUNT(*) AS unknown_rows FROM dbo.Dim_Geography WHERE geography_key = -1;

-- 4. Fact rows on Unknown keys (expected 0)
SELECT
  SUM(CASE WHEN date_key = -1 THEN 1 ELSE 0 END) AS unknown_date_key,
  SUM(CASE WHEN customer_key = -1 THEN 1 ELSE 0 END) AS unknown_customer_key,
  SUM(CASE WHEN seller_key = -1 THEN 1 ELSE 0 END) AS unknown_seller_key,
  SUM(CASE WHEN product_key = -1 THEN 1 ELSE 0 END) AS unknown_product_key,
  SUM(CASE WHEN customer_geography_key = -1 THEN 1 ELSE 0 END) AS unknown_customer_geography_key,
  SUM(CASE WHEN seller_geography_key = -1 THEN 1 ELSE 0 END) AS unknown_seller_geography_key
FROM dbo.Fact_Sales;

-- 5. Unknown payment is allowed only for orders with no payment record (both numbers must match)
SELECT
  (SELECT COUNT(*) FROM dbo.Fact_Sales WHERE payment_key = -1) AS fact_unknown_payment,
  (SELECT COUNT(*) FROM Olist_Staging.dbo.stg_order_items AS i
   WHERE NOT EXISTS (
     SELECT 1 FROM Olist_Staging.dbo.stg_order_payments AS p WHERE p.order_id = i.order_id
   )) AS items_without_payment;

-- 6. Grain check (expected 0)
SELECT COUNT(*) AS duplicate_order_items
FROM (
  SELECT order_id, order_item_id
  FROM dbo.Fact_Sales
  GROUP BY order_id, order_item_id
  HAVING COUNT(*) > 1
) AS d;

-- 7. SSIS row-count log
SELECT package_name, rows_read, rows_loaded, load_date
FROM dbo.Etl_Log
ORDER BY load_date DESC;

GO
