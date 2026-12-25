-- =====================================================
-- 01_create_staging.sql
-- Creates the Olist_Staging database and its 9 to store the raw CSV data.
-- =====================================================

USE master;

GO

IF DB_ID('Olist_Staging') IS NULL
  CREATE DATABASE Olist_Staging;

GO

USE Olist_Staging;

GO

DROP TABLE IF EXISTS dbo.stg_customers;

CREATE TABLE dbo.stg_customers (
  customer_id VARCHAR(50),
  customer_unique_id VARCHAR(50),
  customer_zip_code_prefix VARCHAR(10),
  customer_city NVARCHAR(100),
  customer_state VARCHAR(10)
);

DROP TABLE IF EXISTS dbo.stg_sellers;

CREATE TABLE dbo.stg_sellers (
  seller_id VARCHAR(50),
  seller_zip_code_prefix VARCHAR(10),
  seller_city NVARCHAR(100),
  seller_state VARCHAR(10)
);

DROP TABLE IF EXISTS dbo.stg_geolocation;

CREATE TABLE dbo.stg_geolocation (
  geolocation_zip_code_prefix VARCHAR(10),
  geolocation_lat VARCHAR(40),
  geolocation_lng VARCHAR(40),
  geolocation_city NVARCHAR(100),
  geolocation_state VARCHAR(10)
);

DROP TABLE IF EXISTS dbo.stg_orders;

CREATE TABLE dbo.stg_orders (
  order_id VARCHAR(50),
  customer_id VARCHAR(50),
  order_status VARCHAR(30),
  order_purchase_timestamp VARCHAR(30),
  order_approved_at VARCHAR(30),
  order_delivered_carrier_date VARCHAR(30),
  order_delivered_customer_date VARCHAR(30),
  order_estimated_delivery_date VARCHAR(30)
);

DROP TABLE IF EXISTS dbo.stg_order_items;

CREATE TABLE dbo.stg_order_items (
  order_id VARCHAR(50),
  order_item_id VARCHAR(10),
  product_id VARCHAR(50),
  seller_id VARCHAR(50),
  shipping_limit_date VARCHAR(30),
  price VARCHAR(30),
  freight_value VARCHAR(30)
);

DROP TABLE IF EXISTS dbo.stg_order_payments;

CREATE TABLE dbo.stg_order_payments (
  order_id VARCHAR(50),
  payment_sequential VARCHAR(10),
  payment_type VARCHAR(30),
  payment_installments VARCHAR(10),
  payment_value VARCHAR(30)
);

DROP TABLE IF EXISTS dbo.stg_order_reviews;

CREATE TABLE dbo.stg_order_reviews (
  review_id VARCHAR(50),
  order_id VARCHAR(50),
  review_score VARCHAR(10),
  review_comment_title NVARCHAR(500),
  review_comment_message NVARCHAR(MAX),
  review_creation_date VARCHAR(30),
  review_answer_timestamp VARCHAR(30)
);

DROP TABLE IF EXISTS dbo.stg_products;

CREATE TABLE dbo.stg_products (
  product_id VARCHAR(50),
  product_category_name VARCHAR(100),
  product_name_lenght VARCHAR(20),
  product_description_lenght VARCHAR(20),
  product_photos_qty VARCHAR(20),
  product_weight_g VARCHAR(20),
  product_length_cm VARCHAR(20),
  product_height_cm VARCHAR(20),
  product_width_cm VARCHAR(20)
);

DROP TABLE IF EXISTS dbo.stg_category_translation;

CREATE TABLE dbo.stg_category_translation (
  product_category_name VARCHAR(100),
  product_category_name_english VARCHAR(100)
);

GO
