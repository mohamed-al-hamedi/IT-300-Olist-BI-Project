-- ============-- =====================================================
-- 10_kpis_and_questions.sql
-- Creates an order summary view with one row per order to avoid weighting delivery and review measures by the number of items in each order.
--
-- Calculates 8 business KPIs:
-- 1. Total Revenue
-- 2. Total Orders
-- 3. Average Order Value
-- 4. Freight Ratio
-- 5. Average Delivery Days
-- 6. Late Delivery Rate
-- 7. Average Review Score
-- 8. Repeat Customer Rate
--
-- Answers 10 business questions:
-- Q1: How do revenue and orders evolve by month?
-- Q2: Which product categories earn the most?
-- Q3: Which regions and states generate the most revenue?
-- Q4: Where is delivery slowest and most often late?
-- Q5: Do late deliveries lower review scores?
-- Q6: Which payment types and installment plans are used most?
-- Q7: Who are the top sellers and how are their orders rated?
-- Q8: How heavy is freight relative to price in each region?
-- Q9: Do customers buy more on weekdays or weekends?
-- Q10: Is shipping faster when seller and customer are in the same state?
-- =====================================================

USE Olist_DW;

GO

-- One row per order, so delivery and review measures are not weighted by item count
CREATE OR ALTER VIEW dbo.vw_Order_Summary AS
SELECT
  order_id,
  MAX(date_key) AS date_key,
  MAX(customer_key) AS customer_key,
  MAX(customer_geography_key) AS customer_geography_key,
  MAX(payment_key) AS payment_key,
  MAX(order_status) AS order_status,
  SUM(price) AS revenue,
  SUM(freight_value) AS freight,
  MAX(delivery_days) AS delivery_days,
  MAX(delay_days) AS delay_days,
  MAX(review_score) AS review_score
FROM dbo.Fact_Sales
GROUP BY order_id;

GO

-- KPI 1-4: revenue, orders, average order value, freight ratio
SELECT
  SUM(revenue) AS total_revenue,
  COUNT(*) AS total_orders,
  SUM(revenue) / NULLIF(COUNT(*), 0) AS avg_order_value,
  100.0 * SUM(freight) / NULLIF(SUM(revenue), 0) AS freight_ratio_pct
FROM dbo.vw_Order_Summary
WHERE order_status NOT IN ('canceled', 'unavailable');

-- KPI 5-7: delivery days, late delivery rate, review score
SELECT
  AVG(1.0 * delivery_days) AS avg_delivery_days,
  100.0 * SUM(CASE WHEN delay_days > 0 THEN 1 ELSE 0 END) / NULLIF(COUNT(delay_days), 0) AS late_rate_pct,
  AVG(review_score) AS avg_review_score
FROM dbo.vw_Order_Summary;

-- KPI 8: repeat customer rate
SELECT 100.0 * SUM(CASE WHEN orders > 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS repeat_customer_pct
FROM (
  SELECT c.customer_unique_id, COUNT(*) AS orders
  FROM dbo.vw_Order_Summary AS o
  INNER JOIN dbo.Dim_Customer AS c ON c.customer_key = o.customer_key
  WHERE o.order_status NOT IN ('canceled', 'unavailable')
  GROUP BY c.customer_unique_id
) AS t;

-- Q1: How do revenue and orders evolve by month?
SELECT d.year_number, d.month_number, SUM(o.revenue) AS revenue, COUNT(*) AS orders
FROM dbo.vw_Order_Summary AS o
INNER JOIN dbo.Dim_Date AS d ON d.date_key = o.date_key
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY d.year_number, d.month_number
ORDER BY d.year_number, d.month_number;

-- Q2: Which product categories earn the most?
SELECT TOP 10 p.product_category_name_english, SUM(f.price) AS revenue, COUNT(*) AS items
FROM dbo.Fact_Sales AS f
INNER JOIN dbo.Dim_Product AS p ON p.product_key = f.product_key
WHERE f.order_status NOT IN ('canceled', 'unavailable')
GROUP BY p.product_category_name_english
ORDER BY revenue DESC;

-- Q3: Which regions and states generate the most revenue?
SELECT g.region, g.state, SUM(o.revenue) AS revenue
FROM dbo.vw_Order_Summary AS o
INNER JOIN dbo.Dim_Geography AS g ON g.geography_key = o.customer_geography_key
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY g.region, g.state
ORDER BY revenue DESC;

-- Q4: Where is delivery slowest and most often late?
SELECT
  g.state,
  AVG(1.0 * o.delivery_days) AS avg_delivery_days,
  100.0 * SUM(CASE WHEN o.delay_days > 0 THEN 1 ELSE 0 END) / NULLIF(COUNT(o.delay_days), 0) AS late_rate_pct
FROM dbo.vw_Order_Summary AS o
INNER JOIN dbo.Dim_Geography AS g ON g.geography_key = o.customer_geography_key
GROUP BY g.state
ORDER BY avg_delivery_days DESC;

-- Q5: Do late deliveries lower review scores?
SELECT
  CASE WHEN delay_days > 0 THEN 'Late' ELSE 'On time' END AS delivery_status,
  COUNT(*) AS orders,
  AVG(review_score) AS avg_review_score
FROM dbo.vw_Order_Summary
WHERE delay_days IS NOT NULL
GROUP BY CASE WHEN delay_days > 0 THEN 'Late' ELSE 'On time' END;

-- Q6: Which payment types and installment plans are used most (main payment per order)?
SELECT p.payment_type, p.payment_installments, COUNT(*) AS orders
FROM dbo.vw_Order_Summary AS o
INNER JOIN dbo.Dim_Payment AS p ON p.payment_key = o.payment_key
GROUP BY p.payment_type, p.payment_installments
ORDER BY orders DESC;

-- Q7: Who are the top sellers and how are their orders rated?
SELECT TOP 10 s.seller_id, s.state, SUM(x.revenue) AS revenue, AVG(x.review_score) AS avg_review_score
FROM (
  SELECT seller_key, order_id, SUM(price) AS revenue, MAX(review_score) AS review_score
  FROM dbo.Fact_Sales
  WHERE order_status NOT IN ('canceled', 'unavailable')
  GROUP BY seller_key, order_id
) AS x
INNER JOIN dbo.Dim_Seller AS s ON s.seller_key = x.seller_key
GROUP BY s.seller_id, s.state
ORDER BY revenue DESC;

-- Q8: How heavy is freight relative to price in each region?
SELECT g.region, 100.0 * SUM(o.freight) / NULLIF(SUM(o.revenue), 0) AS freight_ratio_pct
FROM dbo.vw_Order_Summary AS o
INNER JOIN dbo.Dim_Geography AS g ON g.geography_key = o.customer_geography_key
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY g.region
ORDER BY freight_ratio_pct DESC;

-- Q9: Do customers buy more on weekdays or weekends (per day average)?
SELECT d.is_weekend, 1.0 * COUNT(*) / COUNT(DISTINCT d.date_key) AS avg_orders_per_day
FROM dbo.vw_Order_Summary AS o
INNER JOIN dbo.Dim_Date AS d ON d.date_key = o.date_key
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY d.is_weekend;

-- Q10: Is shipping faster when seller and customer are in the same state?
SELECT
  CASE WHEN cg.state = sg.state THEN 'Same state' ELSE 'Different state' END AS route,
  COUNT(*) AS items,
  AVG(1.0 * f.delivery_days) AS avg_delivery_days,
  AVG(f.freight_value) AS avg_freight
FROM dbo.Fact_Sales AS f
INNER JOIN dbo.Dim_Geography AS cg ON cg.geography_key = f.customer_geography_key
INNER JOIN dbo.Dim_Geography AS sg ON sg.geography_key = f.seller_geography_key
WHERE f.delivery_days IS NOT NULL
GROUP BY CASE WHEN cg.state = sg.state THEN 'Same state' ELSE 'Different state' END;

GO
