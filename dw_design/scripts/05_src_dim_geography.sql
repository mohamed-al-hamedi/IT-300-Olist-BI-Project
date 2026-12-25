-- =====================================================
-- 05_src_dim_geography.sql
-- Prepares geographical data from customers, sellers, and geolocation staging tables.
-- Cleans and standardizes city and state names, handles duplicate ZIP codes, and calculates average coordinates for each ZIP code.
-- Provides the prepared dataset used by the SSIS Load_Dim_Geography package to populate Dim_Geography.
-- =====================================================

USE Olist_Staging;

;WITH cust AS (
  SELECT
    LTRIM(RTRIM(customer_zip_code_prefix)) AS zip,
    LOWER(LTRIM(RTRIM(customer_city))) AS city,
    UPPER(LTRIM(RTRIM(customer_state))) AS state,
    COUNT(*) AS record_count
  FROM dbo.stg_customers
  WHERE NULLIF(LTRIM(RTRIM(customer_zip_code_prefix)), '') IS NOT NULL
  GROUP BY
    LTRIM(RTRIM(customer_zip_code_prefix)),
    LOWER(LTRIM(RTRIM(customer_city))),
    UPPER(LTRIM(RTRIM(customer_state)))
),
cust_ranked AS (
  SELECT
    zip, city, state,
    ROW_NUMBER() OVER (PARTITION BY zip ORDER BY record_count DESC, city, state) AS rn
  FROM cust
),
geo AS (
  SELECT
    LTRIM(RTRIM(geolocation_zip_code_prefix)) AS zip,
    LOWER(LTRIM(RTRIM(geolocation_city))) AS city,
    UPPER(LTRIM(RTRIM(geolocation_state))) AS state,
    COUNT(*) AS record_count
  FROM dbo.stg_geolocation
  WHERE NULLIF(LTRIM(RTRIM(geolocation_zip_code_prefix)), '') IS NOT NULL
  GROUP BY
    LTRIM(RTRIM(geolocation_zip_code_prefix)),
    LOWER(LTRIM(RTRIM(geolocation_city))),
    UPPER(LTRIM(RTRIM(geolocation_state)))
),
geo_ranked AS (
  SELECT
    zip, city, state,
    ROW_NUMBER() OVER (PARTITION BY zip ORDER BY record_count DESC, city, state) AS rn
  FROM geo
),
sel AS (
  SELECT
    LTRIM(RTRIM(seller_zip_code_prefix)) AS zip,
    LOWER(LTRIM(RTRIM(seller_city))) AS city,
    UPPER(LTRIM(RTRIM(seller_state))) AS state,
    COUNT(*) AS record_count
  FROM dbo.stg_sellers
  WHERE NULLIF(LTRIM(RTRIM(seller_zip_code_prefix)), '') IS NOT NULL
  GROUP BY
    LTRIM(RTRIM(seller_zip_code_prefix)),
    LOWER(LTRIM(RTRIM(seller_city))),
    UPPER(LTRIM(RTRIM(seller_state)))
),
sel_ranked AS (
  SELECT
    zip, city, state,
    ROW_NUMBER() OVER (PARTITION BY zip ORDER BY record_count DESC, city, state) AS rn
  FROM sel
),
coords_raw AS (
  SELECT
    LTRIM(RTRIM(geolocation_zip_code_prefix)) AS zip,
    TRY_CONVERT(DECIMAL(9,6), LTRIM(RTRIM(geolocation_lat))) AS latitude,
    TRY_CONVERT(DECIMAL(9,6), LTRIM(RTRIM(geolocation_lng))) AS longitude
  FROM dbo.stg_geolocation
),
coords AS (
  SELECT
    zip,
    CAST(AVG(latitude) AS DECIMAL(9,6)) AS latitude,
    CAST(AVG(longitude) AS DECIMAL(9,6)) AS longitude
  FROM coords_raw
  WHERE latitude BETWEEN -33.8 AND 5.3
    AND longitude BETWEEN -74.0 AND -34.7
  GROUP BY zip
),
zips AS (
  SELECT LTRIM(RTRIM(customer_zip_code_prefix)) AS zip
  FROM dbo.stg_customers
  WHERE NULLIF(LTRIM(RTRIM(customer_zip_code_prefix)), '') IS NOT NULL
  UNION
  SELECT LTRIM(RTRIM(seller_zip_code_prefix))
  FROM dbo.stg_sellers
  WHERE NULLIF(LTRIM(RTRIM(seller_zip_code_prefix)), '') IS NOT NULL
  UNION
  SELECT LTRIM(RTRIM(geolocation_zip_code_prefix))
  FROM dbo.stg_geolocation
  WHERE NULLIF(LTRIM(RTRIM(geolocation_zip_code_prefix)), '') IS NOT NULL
)
SELECT
  CAST(RIGHT('00000' + z.zip, 5) AS CHAR(5)) AS zip_code_prefix,
  CAST(COALESCE(c.city, g.city, s.city, N'unknown') AS NVARCHAR(100)) AS city,
  CAST(COALESCE(c.state, g.state, s.state, 'XX') AS CHAR(2)) AS state,
  k.latitude,
  k.longitude
FROM zips AS z
LEFT JOIN cust_ranked AS c ON c.zip = z.zip AND c.rn = 1
LEFT JOIN geo_ranked AS g ON g.zip = z.zip AND g.rn = 1
LEFT JOIN sel_ranked AS s ON s.zip = z.zip AND s.rn = 1
LEFT JOIN coords AS k ON k.zip = z.zip;
