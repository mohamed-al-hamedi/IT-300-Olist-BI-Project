-- =====================================================
-- 03_profiling.sql
-- Examines data quality by checking row counts, duplicates, missing values, invalid formats and inconsistencies.
-- =====================================================

USE Olist_Staging;

GO

-- ---------- 0. Row counts (import check) ----------
-- Expected: customers 99441, sellers 3095, geolocation 1000163,
-- orders 99441, order_items 112650, order_payments 103886,
-- order_reviews 99224, products 32951, category_translation 71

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

-- ---------- 1. CUSTOMERS ----------

-- 1.1 Duplicate customer_id (expected 0) and distinct real customers (expected 96096)
SELECT
  COUNT(*) AS total_rows,
  COUNT(DISTINCT customer_id) AS distinct_customer_id,
  COUNT(DISTINCT customer_unique_id) AS distinct_unique_id
FROM dbo.stg_customers;

-- 1.2 Missing or empty values per column (expected 0 everywhere)
SELECT
  SUM(CASE WHEN NULLIF(LTRIM(RTRIM(customer_id)), '') IS NULL THEN 1 ELSE 0 END) AS null_id,
  SUM(CASE WHEN NULLIF(LTRIM(RTRIM(customer_unique_id)), '') IS NULL THEN 1 ELSE 0 END) AS null_unique_id,
  SUM(CASE WHEN NULLIF(LTRIM(RTRIM(customer_zip_code_prefix)), '') IS NULL THEN 1 ELSE 0 END) AS null_zip,
  SUM(CASE WHEN NULLIF(LTRIM(RTRIM(customer_city)), '') IS NULL THEN 1 ELSE 0 END) AS null_city,
  SUM(CASE WHEN NULLIF(LTRIM(RTRIM(customer_state)), '') IS NULL THEN 1 ELSE 0 END) AS null_state
FROM dbo.stg_customers;

-- 1.3 Format problems: zip not 5 characters, state not 2 characters (expected 0)
SELECT
  SUM(CASE WHEN LEN(customer_zip_code_prefix) <> 5 THEN 1 ELSE 0 END) AS bad_zip_length,
  SUM(CASE WHEN LEN(customer_state) <> 2 THEN 1 ELSE 0 END) AS bad_state_length
FROM dbo.stg_customers;

-- 1.4 Zip prefixes linked to more than one city spelling (expected 39)
SELECT COUNT(*) AS zips_with_many_cities
FROM (
  SELECT customer_zip_code_prefix
  FROM dbo.stg_customers
  GROUP BY customer_zip_code_prefix
  HAVING COUNT(DISTINCT customer_city) > 1
) AS t;

-- 1.5 Cities containing unexpected characters (expected about 53)
SELECT DISTINCT customer_city
FROM dbo.stg_customers
WHERE customer_city LIKE '%[^a-z ]%' COLLATE Latin1_General_BIN
ORDER BY customer_city;

-- 1.6 Customers per state (sanity check, expected 27 states)
SELECT customer_state, COUNT(*) AS customers
FROM dbo.stg_customers
GROUP BY customer_state
ORDER BY customers DESC;

GO

-- ---------- 2. SELLERS ----------

-- 2.1 Duplicate seller_id (expected 0 of 3095)
SELECT COUNT(*) AS total_rows, COUNT(DISTINCT seller_id) AS distinct_seller_id
FROM dbo.stg_sellers;

-- 2.2 Missing or empty values (expected 0)
SELECT
  SUM(CASE WHEN NULLIF(LTRIM(RTRIM(seller_zip_code_prefix)), '') IS NULL THEN 1 ELSE 0 END) AS null_zip,
  SUM(CASE WHEN NULLIF(LTRIM(RTRIM(seller_city)), '') IS NULL THEN 1 ELSE 0 END) AS null_city,
  SUM(CASE WHEN NULLIF(LTRIM(RTRIM(seller_state)), '') IS NULL THEN 1 ELSE 0 END) AS null_state
FROM dbo.stg_sellers;

-- 2.3 Dirty city values: slashes, dashes, commas, digits, accents (cleaning rule needed)
-- Examples seen: 'sao paulo / sao paulo', 'lages - sc', 'auriflama/sp', '04482255'
SELECT seller_city, seller_state, COUNT(*) AS sellers
FROM dbo.stg_sellers
WHERE seller_city LIKE '%[^a-z ]%' COLLATE Latin1_General_BIN
GROUP BY seller_city, seller_state
ORDER BY seller_city;

GO

-- ---------- 3. GEOLOCATION ----------

-- 3.1 Exact duplicate rows (expected 261831) and distinct zip prefixes (expected 19015)
SELECT
  COUNT(*) AS total_rows,
  COUNT(*) - COUNT(DISTINCT CONCAT(geolocation_zip_code_prefix, '|', geolocation_lat, '|', geolocation_lng, '|', geolocation_city, '|', geolocation_state)) AS exact_duplicates,
  COUNT(DISTINCT geolocation_zip_code_prefix) AS distinct_zips
FROM dbo.stg_geolocation;

-- 3.2 Coordinates that fail numeric conversion (expected 0)
SELECT COUNT(*) AS bad_coordinates
FROM dbo.stg_geolocation
WHERE TRY_CAST(geolocation_lat AS FLOAT) IS NULL
  OR TRY_CAST(geolocation_lng AS FLOAT) IS NULL;

-- 3.3 Outliers: coordinates outside the Brazil bounding box (expected 42)
SELECT COUNT(*) AS outside_brazil
FROM dbo.stg_geolocation
WHERE TRY_CAST(geolocation_lat AS FLOAT) NOT BETWEEN -33.8 AND 5.3
  OR TRY_CAST(geolocation_lng AS FLOAT) NOT BETWEEN -74.0 AND -34.7;

-- 3.4 Zip prefixes with several city spellings (expected 8556) or several states (expected 8)
SELECT
  SUM(CASE WHEN cities > 1 THEN 1 ELSE 0 END) AS zips_many_cities,
  SUM(CASE WHEN states > 1 THEN 1 ELSE 0 END) AS zips_many_states
FROM (
  SELECT
    COUNT(DISTINCT geolocation_city) AS cities,
    COUNT(DISTINCT geolocation_state) AS states
  FROM dbo.stg_geolocation
  GROUP BY geolocation_zip_code_prefix
) AS t;

-- 3.5 Spelling errors in city names: the 10 zips with the most spellings
-- (examples seen elsewhere in the file: 'sãopaulo', 'sa£o paulo')
SELECT TOP 10
  geolocation_zip_code_prefix,
  COUNT(DISTINCT geolocation_city) AS spellings
FROM dbo.stg_geolocation
GROUP BY geolocation_zip_code_prefix
ORDER BY spellings DESC;

GO

-- ---------- 4. CROSS CHECKS (Dim_Geography design) ----------

-- 4.1 Customer rows whose zip is missing in geolocation (expected 278 rows, 157 zips)
SELECT COUNT(*) AS customers_without_geo, COUNT(DISTINCT c.customer_zip_code_prefix) AS zips
FROM dbo.stg_customers AS c
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.stg_geolocation AS g
  WHERE g.geolocation_zip_code_prefix = c.customer_zip_code_prefix
);

-- 4.2 Seller rows whose zip is missing in geolocation (expected 7)
SELECT COUNT(*) AS sellers_without_geo
FROM dbo.stg_sellers AS s
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.stg_geolocation AS g
  WHERE g.geolocation_zip_code_prefix = s.seller_zip_code_prefix
);

-- 4.3 Size of Dim_Geography if built from all three sources (expected 19177)
SELECT COUNT(*) AS dim_geography_rows
FROM (
  SELECT customer_zip_code_prefix AS zip FROM dbo.stg_customers
  UNION
  SELECT seller_zip_code_prefix FROM dbo.stg_sellers
  UNION
  SELECT geolocation_zip_code_prefix FROM dbo.stg_geolocation
) AS z;

GO

-- ---------- 5. ORDERS ----------

-- 5.1 Duplicates and missing dates
SELECT
  COUNT(*) AS total_rows,
  COUNT(DISTINCT order_id) AS distinct_order_id,
  SUM(CASE WHEN TRY_CONVERT(DATETIME2, order_purchase_timestamp) IS NULL THEN 1 ELSE 0 END) AS no_purchase_date,
  SUM(CASE WHEN TRY_CONVERT(DATETIME2, order_delivered_customer_date) IS NULL THEN 1 ELSE 0 END) AS no_delivery_date
FROM dbo.stg_orders;

-- 5.2 Status distribution
SELECT order_status, COUNT(*) AS orders
FROM dbo.stg_orders
GROUP BY order_status
ORDER BY orders DESC;

-- 5.3 Orders without items (expected 775)
SELECT COUNT(*) AS orders_without_items
FROM dbo.stg_orders AS o
WHERE NOT EXISTS (SELECT 1 FROM dbo.stg_order_items AS i WHERE i.order_id = o.order_id);

GO

-- ---------- 6. ORDER ITEMS ----------

-- 6.1 Duplicate grain (expected 0)
SELECT order_id, order_item_id, COUNT(*) AS copies
FROM dbo.stg_order_items
GROUP BY order_id, order_item_id
HAVING COUNT(*) > 1;

-- 6.2 Price and freight ranges
SELECT
  MIN(TRY_CONVERT(DECIMAL(12,2), price)) AS min_price,
  MAX(TRY_CONVERT(DECIMAL(12,2), price)) AS max_price,
  MIN(TRY_CONVERT(DECIMAL(12,2), freight_value)) AS min_freight,
  MAX(TRY_CONVERT(DECIMAL(12,2), freight_value)) AS max_freight
FROM dbo.stg_order_items;

GO

-- ---------- 7. PAYMENTS ----------

-- 7.1 Orders with several payment rows (expected 2961)
SELECT COUNT(*) AS orders_with_many_payments
FROM (
  SELECT order_id
  FROM dbo.stg_order_payments
  GROUP BY order_id
  HAVING COUNT(*) > 1
) AS t;

-- 7.2 Types, installments and values
SELECT
  payment_type,
  COUNT(*) AS payment_rows,
  MIN(TRY_CONVERT(INT, payment_installments)) AS min_installments,
  MAX(TRY_CONVERT(INT, payment_installments)) AS max_installments,
  MIN(TRY_CONVERT(DECIMAL(12,2), payment_value)) AS min_value
FROM dbo.stg_order_payments
GROUP BY payment_type;

GO

-- ---------- 8. REVIEWS ----------

-- 8.1 Score distribution
SELECT review_score, COUNT(*) AS reviews
FROM dbo.stg_order_reviews
GROUP BY review_score
ORDER BY review_score;

-- 8.2 Orders with several reviews
SELECT COUNT(*) AS orders_with_many_reviews
FROM (
  SELECT order_id
  FROM dbo.stg_order_reviews
  GROUP BY order_id
  HAVING COUNT(*) > 1
) AS t;

GO

-- ---------- 9. PRODUCTS ----------

-- 9.1 Missing category (expected 610) and missing weight
SELECT
  SUM(CASE WHEN NULLIF(product_category_name, '') IS NULL THEN 1 ELSE 0 END) AS no_category,
  SUM(CASE WHEN NULLIF(product_weight_g, '') IS NULL THEN 1 ELSE 0 END) AS no_weight
FROM dbo.stg_products;

-- 9.2 Categories with no English translation
SELECT p.product_category_name, COUNT(*) AS products
FROM dbo.stg_products AS p
LEFT JOIN dbo.stg_category_translation AS t
  ON t.product_category_name = p.product_category_name
WHERE NULLIF(p.product_category_name, '') IS NOT NULL
  AND t.product_category_name IS NULL
GROUP BY p.product_category_name;

GO
