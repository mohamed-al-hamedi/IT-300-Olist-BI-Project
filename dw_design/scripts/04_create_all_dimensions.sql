-- =====================================================
-- 04_create_all_dimensions.sql
-- Creates the Olist_DW database and its 6 dimension tables, inserts Unknown records (-1), and creates the ETL logging table.
-- =====================================================

USE master;

GO

IF DB_ID(N'Olist_DW') IS NULL CREATE DATABASE Olist_DW;

GO

USE Olist_DW;

GO

IF OBJECT_ID(N'dbo.Dim_Geography', N'U') IS NULL
BEGIN
  CREATE TABLE dbo.Dim_Geography(
    geography_key INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Dim_Geography PRIMARY KEY,
    zip_code_prefix CHAR(5) NOT NULL,
    city NVARCHAR(100) NOT NULL,
    state CHAR(2) NOT NULL,
    region VARCHAR(20) NOT NULL,
    latitude DECIMAL(9,6) NULL,
    longitude DECIMAL(9,6) NULL,
    has_coordinates BIT NOT NULL,
    etl_load_date DATETIME2 NOT NULL CONSTRAINT DF_Dim_Geography_load DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_Dim_Geography_zip UNIQUE(zip_code_prefix)
  );
END;

IF OBJECT_ID(N'dbo.Dim_Customer', N'U') IS NULL
BEGIN
  CREATE TABLE dbo.Dim_Customer(
    customer_key INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Dim_Customer PRIMARY KEY,
    customer_id VARCHAR(50) NOT NULL,
    customer_unique_id VARCHAR(50) NOT NULL,
    zip_code_prefix CHAR(5) NOT NULL,
    city NVARCHAR(100) NOT NULL,
    state CHAR(2) NOT NULL,
    etl_load_date DATETIME2 NOT NULL CONSTRAINT DF_Dim_Customer_load DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_Dim_Customer_id UNIQUE(customer_id)
  );
END;

IF OBJECT_ID(N'dbo.Dim_Seller', N'U') IS NULL
BEGIN
  CREATE TABLE dbo.Dim_Seller(
    seller_key INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Dim_Seller PRIMARY KEY,
    seller_id VARCHAR(50) NOT NULL,
    zip_code_prefix CHAR(5) NOT NULL,
    city NVARCHAR(100) NOT NULL,
    state CHAR(2) NOT NULL,
    etl_load_date DATETIME2 NOT NULL CONSTRAINT DF_Dim_Seller_load DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_Dim_Seller_id UNIQUE(seller_id)
  );
END;

IF OBJECT_ID(N'dbo.Dim_Date', N'U') IS NULL
BEGIN
  CREATE TABLE dbo.Dim_Date(
    date_key INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Dim_Date PRIMARY KEY,
    calendar_date DATE NULL,
    day_number TINYINT NULL,
    day_name NVARCHAR(20) NULL,
    day_of_week TINYINT NULL,
    week_number TINYINT NULL,
    month_number TINYINT NULL,
    month_name NVARCHAR(20) NULL,
    quarter_number TINYINT NULL,
    year_number SMALLINT NULL,
    is_weekend BIT NULL,
    CONSTRAINT UQ_Dim_Date_calendar_date UNIQUE(calendar_date)
  );
END;

IF OBJECT_ID(N'dbo.Dim_Product', N'U') IS NULL
BEGIN
  CREATE TABLE dbo.Dim_Product(
    product_key INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Dim_Product PRIMARY KEY,
    product_id VARCHAR(50) NOT NULL,
    product_category_name NVARCHAR(100) NULL,
    product_category_name_english NVARCHAR(100) NOT NULL,
    product_name_length INT NULL,
    product_description_length INT NULL,
    product_photos_qty INT NULL,
    product_weight_g DECIMAL(12,2) NULL,
    product_length_cm DECIMAL(12,2) NULL,
    product_height_cm DECIMAL(12,2) NULL,
    product_width_cm DECIMAL(12,2) NULL,
    etl_load_date DATETIME2 NOT NULL CONSTRAINT DF_Dim_Product_load DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_Dim_Product_id UNIQUE(product_id)
  );
END;

IF OBJECT_ID(N'dbo.Dim_Payment', N'U') IS NULL
BEGIN
  CREATE TABLE dbo.Dim_Payment(
    payment_key INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Dim_Payment PRIMARY KEY,
    payment_type VARCHAR(30) NOT NULL,
    payment_installments INT NOT NULL,
    etl_load_date DATETIME2 NOT NULL CONSTRAINT DF_Dim_Payment_load DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_Dim_Payment_type_installments UNIQUE(payment_type,payment_installments)
  );
END;

GO

-- Unknown members. IDENTITY_INSERT is used only when the row is missing.
IF NOT EXISTS(SELECT 1 FROM dbo.Dim_Geography WHERE geography_key=-1)
BEGIN
  SET IDENTITY_INSERT dbo.Dim_Geography ON;
  INSERT dbo.Dim_Geography(geography_key,zip_code_prefix,city,state,region,latitude,longitude,has_coordinates)
  VALUES(-1,'00000',N'Unknown','XX','Unknown',NULL,NULL,0);
  SET IDENTITY_INSERT dbo.Dim_Geography OFF;
END;

IF NOT EXISTS(SELECT 1 FROM dbo.Dim_Customer WHERE customer_key=-1)
BEGIN
  SET IDENTITY_INSERT dbo.Dim_Customer ON;
  INSERT dbo.Dim_Customer(customer_key,customer_id,customer_unique_id,zip_code_prefix,city,state)
  VALUES(-1,'Unknown','Unknown','00000',N'Unknown','XX');
  SET IDENTITY_INSERT dbo.Dim_Customer OFF;
END;

IF NOT EXISTS(SELECT 1 FROM dbo.Dim_Seller WHERE seller_key=-1)
BEGIN
  SET IDENTITY_INSERT dbo.Dim_Seller ON;
  INSERT dbo.Dim_Seller(seller_key,seller_id,zip_code_prefix,city,state)
  VALUES(-1,'Unknown','00000',N'Unknown','XX');
  SET IDENTITY_INSERT dbo.Dim_Seller OFF;
END;

IF NOT EXISTS(SELECT 1 FROM dbo.Dim_Date WHERE date_key=-1)
BEGIN
  SET IDENTITY_INSERT dbo.Dim_Date ON;
  INSERT dbo.Dim_Date(date_key,calendar_date,day_number,day_name,day_of_week,week_number,month_number,month_name,quarter_number,year_number,is_weekend)
  VALUES(-1,NULL,NULL,N'Unknown',NULL,NULL,NULL,N'Unknown',NULL,NULL,NULL);
  SET IDENTITY_INSERT dbo.Dim_Date OFF;
END;

IF NOT EXISTS(SELECT 1 FROM dbo.Dim_Product WHERE product_key=-1)
BEGIN
  SET IDENTITY_INSERT dbo.Dim_Product ON;
  INSERT dbo.Dim_Product(product_key,product_id,product_category_name,product_category_name_english)
  VALUES(-1,'Unknown',N'Unknown',N'Unknown');
  SET IDENTITY_INSERT dbo.Dim_Product OFF;
END;

IF NOT EXISTS(SELECT 1 FROM dbo.Dim_Payment WHERE payment_key=-1)
BEGIN
  SET IDENTITY_INSERT dbo.Dim_Payment ON;
  INSERT dbo.Dim_Payment(payment_key,payment_type,payment_installments)
  VALUES(-1,'unknown',0);
  SET IDENTITY_INSERT dbo.Dim_Payment OFF;
END;

GO

-- Dim_Date load timestamp (added to an existing table without losing data)
IF COL_LENGTH('dbo.Dim_Date', 'etl_load_date') IS NULL
  ALTER TABLE dbo.Dim_Date
  ADD etl_load_date DATETIME2 NOT NULL CONSTRAINT DF_Dim_Date_load DEFAULT SYSDATETIME();

GO

-- Row-count log filled by the SSIS packages
IF OBJECT_ID(N'dbo.Etl_Log', N'U') IS NULL
  CREATE TABLE dbo.Etl_Log (
    log_id INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Etl_Log PRIMARY KEY,
    package_name NVARCHAR(100) NOT NULL,
    rows_read INT NOT NULL,
    rows_loaded INT NOT NULL,
    load_date DATETIME2 NOT NULL CONSTRAINT DF_Etl_Log_load DEFAULT SYSDATETIME()
  );

GO
