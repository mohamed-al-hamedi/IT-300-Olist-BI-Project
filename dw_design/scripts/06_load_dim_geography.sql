-- =====================================================
-- 06_load_dim_geography.sql
-- Loads geographical data into Dim_Geography by combining customer, seller and geolocation records.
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

  DELETE FROM dbo.Dim_Geography WHERE geography_key <> -1;

  DBCC CHECKIDENT ('dbo.Dim_Geography', RESEED, 0) WITH NO_INFOMSGS;

  ;WITH cust AS (
    SELECT
      LTRIM(RTRIM(customer_zip_code_prefix)) AS zip,
      LOWER(LTRIM(RTRIM(customer_city))) AS city,
      UPPER(LTRIM(RTRIM(customer_state))) AS state,
      COUNT(*) AS record_count
    FROM Olist_Staging.dbo.stg_customers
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
    FROM Olist_Staging.dbo.stg_geolocation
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
    FROM Olist_Staging.dbo.stg_sellers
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
    FROM Olist_Staging.dbo.stg_geolocation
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
    FROM Olist_Staging.dbo.stg_customers
    WHERE NULLIF(LTRIM(RTRIM(customer_zip_code_prefix)), '') IS NOT NULL
    UNION
    SELECT LTRIM(RTRIM(seller_zip_code_prefix))
    FROM Olist_Staging.dbo.stg_sellers
    WHERE NULLIF(LTRIM(RTRIM(seller_zip_code_prefix)), '') IS NOT NULL
    UNION
    SELECT LTRIM(RTRIM(geolocation_zip_code_prefix))
    FROM Olist_Staging.dbo.stg_geolocation
    WHERE NULLIF(LTRIM(RTRIM(geolocation_zip_code_prefix)), '') IS NOT NULL
  ),
  geography_source AS (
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
    LEFT JOIN coords AS k ON k.zip = z.zip
  )
  INSERT INTO dbo.Dim_Geography (
    zip_code_prefix, city, state, region, latitude, longitude, has_coordinates
  )
  SELECT
    zip_code_prefix,
    city,
    state,
    CASE
      WHEN state IN ('AC','AP','AM','PA','RO','RR','TO') THEN 'North'
      WHEN state IN ('AL','BA','CE','MA','PB','PE','PI','RN','SE') THEN 'Northeast'
      WHEN state IN ('DF','GO','MT','MS') THEN 'Central-West'
      WHEN state IN ('ES','MG','RJ','SP') THEN 'Southeast'
      WHEN state IN ('PR','RS','SC') THEN 'South'
      ELSE 'Unknown'
    END,
    latitude,
    longitude,
    CASE WHEN latitude IS NOT NULL AND longitude IS NOT NULL THEN 1 ELSE 0 END
  FROM geography_source;

  COMMIT TRANSACTION;
END TRY
BEGIN CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

  THROW;
END CATCH;

GO

SELECT
  COUNT(*) AS total_rows,
  SUM(CASE WHEN geography_key <> -1 AND has_coordinates = 1 THEN 1 ELSE 0 END) AS with_coordinates
FROM dbo.Dim_Geography;

GO
