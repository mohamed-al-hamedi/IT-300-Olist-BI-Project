-- =====================================================
-- 11_ssis_support.sql
-- Creates the supporting objects required by SSIS, including the ETL error logging table and stored procedures for recording errors and dimension loads.
-- Also checks database collations and code pages.
-- =====================================================

USE Olist_DW;

GO

-- Both databases must use code page 1252 (the package metadata expects it)
SELECT
  name AS database_name,
  collation_name,
  COLLATIONPROPERTY(collation_name, 'CodePage') AS code_page
FROM sys.databases
WHERE name IN (N'Olist_Staging', N'Olist_DW');

GO

IF OBJECT_ID(N'dbo.Etl_Error_Log', N'U') IS NULL
  CREATE TABLE dbo.Etl_Error_Log (
    error_id INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Etl_Error_Log PRIMARY KEY,
    package_name NVARCHAR(100) NOT NULL,
    source_name NVARCHAR(200) NULL,
    error_message NVARCHAR(4000) NULL,
    error_date DATETIME2 NOT NULL CONSTRAINT DF_Etl_Error_Log_date DEFAULT SYSDATETIME()
  );

GO

CREATE OR ALTER PROCEDURE dbo.usp_Etl_LogError
  @package_name NVARCHAR(100),
  @source_name NVARCHAR(200),
  @error_message NVARCHAR(4000)
AS
BEGIN
  SET NOCOUNT ON;

  INSERT INTO dbo.Etl_Error_Log (package_name, source_name, error_message)
  VALUES (@package_name, @source_name, @error_message);
END;

GO

CREATE OR ALTER PROCEDURE dbo.usp_Etl_LogDimension
  @package_name NVARCHAR(100),
  @rows_read INT,
  @table_name SYSNAME
AS
BEGIN
  SET NOCOUNT ON;

  DECLARE @loaded INT;

  DECLARE @unknown INT;

  SELECT
    @loaded = SUM(CASE WHEN k <> -1 THEN 1 ELSE 0 END),
    @unknown = SUM(CASE WHEN k = -1 THEN 1 ELSE 0 END)
  FROM (
    SELECT customer_key AS k FROM dbo.Dim_Customer WHERE @table_name = N'Dim_Customer'
    UNION ALL SELECT seller_key FROM dbo.Dim_Seller WHERE @table_name = N'Dim_Seller'
    UNION ALL SELECT geography_key FROM dbo.Dim_Geography WHERE @table_name = N'Dim_Geography'
    UNION ALL SELECT date_key FROM dbo.Dim_Date WHERE @table_name = N'Dim_Date'
    UNION ALL SELECT product_key FROM dbo.Dim_Product WHERE @table_name = N'Dim_Product'
    UNION ALL SELECT payment_key FROM dbo.Dim_Payment WHERE @table_name = N'Dim_Payment'
  ) AS d;

  INSERT INTO dbo.Etl_Log (package_name, rows_read, rows_loaded)
  VALUES (@package_name, @rows_read, COALESCE(@loaded, 0));

  IF COALESCE(@unknown, 0) <> 1
    THROW 50002, 'The Unknown (-1) member is missing.', 1;

  IF COALESCE(@loaded, 0) = 0
    THROW 50003, 'No rows were loaded into the dimension.', 1;
END;

GO
