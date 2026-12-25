-- =====================================================
-- 12_etl_reconciliation.sql
-- Creates a reconciliation view to compare expected and actual ETL row counts for all SSIS packages.
-- Identifies rejected rows and reports execution results (PASS, CHECK or NOT RUN).
-- Also displays the latest ETL errors.
-- =====================================================

USE Olist_DW;

GO

CREATE OR ALTER VIEW dbo.vw_Etl_Reconciliation AS
WITH expected (package_name, expected_rows) AS (
  SELECT package_name, expected_rows
  FROM (VALUES
    (N'Load_Staging.stg_customers', 99441),
    (N'Load_Staging.stg_sellers', 3095),
    (N'Load_Staging.stg_geolocation', 1000163),
    (N'Load_Staging.stg_orders', 99441),
    (N'Load_Staging.stg_order_items', 112650),
    (N'Load_Staging.stg_order_payments', 103886),
    (N'Load_Staging.stg_order_reviews', 99224),
    (N'Load_Staging.stg_products', 32951),
    (N'Load_Staging.stg_category_translation', 71),
    (N'Load_Dim_Geography', 19177),
    (N'Load_Dim_Date', 774),
    (N'Load_Dim_Customer', 99441),
    (N'Load_Dim_Seller', 3095),
    (N'Load_Dim_Product', 32951),
    (N'Load_Dim_Payment', 28),
    (N'Load_Fact_Sales', 112650)
  ) AS v (package_name, expected_rows)
),
latest AS (
  SELECT
    package_name, rows_read, rows_loaded, load_date,
    ROW_NUMBER() OVER (PARTITION BY package_name ORDER BY log_id DESC) AS rn
  FROM dbo.Etl_Log
)
SELECT
  e.package_name,
  e.expected_rows,
  l.rows_read,
  l.rows_loaded,
  l.rows_read - l.rows_loaded AS rows_rejected,
  CASE
    WHEN l.package_name IS NULL THEN 'NOT RUN'
    WHEN l.rows_loaded = e.expected_rows AND l.rows_read = l.rows_loaded THEN 'PASS'
    ELSE 'CHECK'
  END AS result,
  l.load_date
FROM expected AS e
LEFT JOIN latest AS l ON l.package_name = e.package_name AND l.rn = 1;

GO

SELECT * FROM dbo.vw_Etl_Reconciliation ORDER BY load_date, package_name;

-- Errors raised by the OnError handlers (empty when everything ran cleanly)
SELECT TOP (50) * FROM dbo.Etl_Error_Log ORDER BY error_id DESC;

GO
