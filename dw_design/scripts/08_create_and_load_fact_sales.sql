-- Fact_Sales-- =====================================================
-- 08_create_and_load_fact_sales.sql
-- Creates and populates Fact_Sales by combining order items, payments, reviews and dimension keys.
-- =====================================================

USE Olist_DW;

GO

SET NOCOUNT ON;

SET XACT_ABORT ON;

IF OBJECT_ID(N'dbo.Fact_Sales',N'U') IS NULL
BEGIN
  CREATE TABLE dbo.Fact_Sales(
    sales_key BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Fact_Sales PRIMARY KEY,
    order_id VARCHAR(50) NOT NULL,
    order_item_id INT NOT NULL,
    date_key INT NOT NULL,
    customer_key INT NOT NULL,
    seller_key INT NOT NULL,
    product_key INT NOT NULL,
    payment_key INT NOT NULL,
    customer_geography_key INT NOT NULL,
    seller_geography_key INT NOT NULL,
    price DECIMAL(12,2) NOT NULL,
    freight_value DECIMAL(12,2) NOT NULL,
    payment_value DECIMAL(12,2) NOT NULL,
    delivery_days INT NULL,
    delay_days INT NULL,
    review_score DECIMAL(3,2) NULL,
    order_status VARCHAR(30) NOT NULL,
    etl_load_date DATETIME2 NOT NULL CONSTRAINT DF_Fact_Sales_load DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_Fact_Sales_order_item UNIQUE(order_id,order_item_id),
    CONSTRAINT FK_Fact_Sales_Date FOREIGN KEY(date_key) REFERENCES dbo.Dim_Date(date_key),
    CONSTRAINT FK_Fact_Sales_Customer FOREIGN KEY(customer_key) REFERENCES dbo.Dim_Customer(customer_key),
    CONSTRAINT FK_Fact_Sales_Seller FOREIGN KEY(seller_key) REFERENCES dbo.Dim_Seller(seller_key),
    CONSTRAINT FK_Fact_Sales_Product FOREIGN KEY(product_key) REFERENCES dbo.Dim_Product(product_key),
    CONSTRAINT FK_Fact_Sales_Payment FOREIGN KEY(payment_key) REFERENCES dbo.Dim_Payment(payment_key),
    CONSTRAINT FK_Fact_Sales_Customer_Geography FOREIGN KEY(customer_geography_key) REFERENCES dbo.Dim_Geography(geography_key),
    CONSTRAINT FK_Fact_Sales_Seller_Geography FOREIGN KEY(seller_geography_key) REFERENCES dbo.Dim_Geography(geography_key)
  );
END;

GO

BEGIN TRY
  BEGIN TRANSACTION;

  DELETE FROM dbo.Fact_Sales;

  DBCC CHECKIDENT ('dbo.Fact_Sales', RESEED, 0) WITH NO_INFOMSGS;

  ;WITH orders_clean AS (
    SELECT
      LTRIM(RTRIM(order_id)) AS order_id,
      LTRIM(RTRIM(customer_id)) AS customer_id,
      LOWER(LTRIM(RTRIM(order_status))) AS order_status,
      TRY_CONVERT(DATETIME2, order_purchase_timestamp) AS purchase_ts,
      TRY_CONVERT(DATETIME2, order_delivered_customer_date) AS delivered_ts,
      TRY_CONVERT(DATETIME2, order_estimated_delivery_date) AS estimated_ts
    FROM Olist_Staging.dbo.stg_orders
  ),
  payments AS (
    SELECT
      LTRIM(RTRIM(order_id)) AS order_id,
      LOWER(LTRIM(RTRIM(payment_type))) AS payment_type,
      COALESCE(TRY_CONVERT(INT, payment_installments), 0) AS payment_installments,
      COALESCE(TRY_CONVERT(DECIMAL(14,2), payment_value), 0) AS payment_value
    FROM Olist_Staging.dbo.stg_order_payments
  ),
  payment_order AS (
    SELECT order_id, SUM(payment_value) AS total_payment
    FROM payments
    GROUP BY order_id
  ),
  payment_choice AS (
    SELECT
      order_id, payment_type, payment_installments,
      ROW_NUMBER() OVER (
        PARTITION BY order_id
        ORDER BY SUM(payment_value) DESC, payment_type, payment_installments
      ) AS rn
    FROM payments
    GROUP BY order_id, payment_type, payment_installments
  ),
  reviews AS (
    SELECT
      LTRIM(RTRIM(order_id)) AS order_id,
      TRY_CONVERT(DECIMAL(3,2), review_score) AS review_score,
      ROW_NUMBER() OVER (
        PARTITION BY LTRIM(RTRIM(order_id))
        ORDER BY
          TRY_CONVERT(DATETIME2, review_creation_date) DESC,
          TRY_CONVERT(DATETIME2, review_answer_timestamp) DESC,
          review_id
      ) AS rn
    FROM Olist_Staging.dbo.stg_order_reviews
    WHERE TRY_CONVERT(DECIMAL(3,2), review_score) BETWEEN 1 AND 5
  ),
  items AS (
    SELECT
      LTRIM(RTRIM(order_id)) AS order_id,
      TRY_CONVERT(INT, order_item_id) AS order_item_id,
      LTRIM(RTRIM(product_id)) AS product_id,
      LTRIM(RTRIM(seller_id)) AS seller_id,
      COALESCE(TRY_CONVERT(DECIMAL(12,2), price), 0) AS price,
      COALESCE(TRY_CONVERT(DECIMAL(12,2), freight_value), 0) AS freight_value
    FROM Olist_Staging.dbo.stg_order_items
    WHERE TRY_CONVERT(INT, order_item_id) IS NOT NULL
  ),
  items_running AS (
    SELECT
      *,
      SUM(price + freight_value) OVER (PARTITION BY order_id) AS order_gross,
      SUM(price + freight_value) OVER (
        PARTITION BY order_id ORDER BY order_item_id ROWS UNBOUNDED PRECEDING
      ) AS running_gross
    FROM items
  ),
  joined AS (
    SELECT
      i.order_id, i.order_item_id, i.product_id, i.seller_id, i.price, i.freight_value,
      o.customer_id, o.order_status, o.purchase_ts, o.delivered_ts, o.estimated_ts,
      pc.payment_type, pc.payment_installments,
      r.review_score,
      CASE WHEN i.order_gross = 0 THEN 0 ELSE
        ROUND(COALESCE(po.total_payment, 0) * i.running_gross / i.order_gross, 2)
        - ROUND(COALESCE(po.total_payment, 0) * (i.running_gross - i.price - i.freight_value) / i.order_gross, 2)
      END AS payment_value
    FROM items_running AS i
    LEFT JOIN orders_clean AS o ON o.order_id = i.order_id
    LEFT JOIN payment_order AS po ON po.order_id = i.order_id
    LEFT JOIN payment_choice AS pc ON pc.order_id = i.order_id AND pc.rn = 1
    LEFT JOIN reviews AS r ON r.order_id = i.order_id AND r.rn = 1
  )
  INSERT INTO dbo.Fact_Sales (
    order_id, order_item_id, date_key, customer_key, seller_key, product_key, payment_key,
    customer_geography_key, seller_geography_key, price, freight_value, payment_value,
    delivery_days, delay_days, review_score, order_status
  )
  SELECT
    j.order_id,
    j.order_item_id,
    COALESCE(dd.date_key, -1),
    COALESCE(dc.customer_key, -1),
    COALESCE(ds.seller_key, -1),
    COALESCE(dp.product_key, -1),
    COALESCE(dpay.payment_key, -1),
    COALESCE(gc.geography_key, -1),
    COALESCE(gs.geography_key, -1),
    j.price,
    j.freight_value,
    CAST(j.payment_value AS DECIMAL(12,2)) AS payment_value,
    DATEDIFF(DAY, CAST(j.purchase_ts AS DATE), CAST(j.delivered_ts AS DATE)) AS delivery_days,
    DATEDIFF(DAY, CAST(j.estimated_ts AS DATE), CAST(j.delivered_ts AS DATE)) AS delay_days,
    j.review_score,
    CAST(COALESCE(NULLIF(j.order_status, ''), 'unknown') AS VARCHAR(30)) AS order_status
  FROM joined AS j
  LEFT JOIN dbo.Dim_Date AS dd ON dd.calendar_date = CAST(j.purchase_ts AS DATE)
  LEFT JOIN dbo.Dim_Customer AS dc ON dc.customer_id = j.customer_id
  LEFT JOIN dbo.Dim_Seller AS ds ON ds.seller_id = j.seller_id
  LEFT JOIN dbo.Dim_Product AS dp ON dp.product_id = j.product_id
  LEFT JOIN dbo.Dim_Payment AS dpay
    ON dpay.payment_type = COALESCE(NULLIF(j.payment_type, ''), 'unknown')
    AND dpay.payment_installments = COALESCE(j.payment_installments, 0)
  LEFT JOIN dbo.Dim_Geography AS gc ON gc.zip_code_prefix = dc.zip_code_prefix
  LEFT JOIN dbo.Dim_Geography AS gs ON gs.zip_code_prefix = ds.zip_code_prefix;

  COMMIT TRANSACTION;
END TRY
BEGIN CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

  THROW;
END CATCH;

GO

SELECT COUNT(*) AS fact_rows, COUNT(DISTINCT order_id) AS distinct_orders
FROM dbo.Fact_Sales;

GO
