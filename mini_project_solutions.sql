ALTER TABLE ext_customers ADD PRIMARY KEY (customer_id);
ALTER TABLE ext_order_items ADD PRIMARY KEY (order_item_id);
ALTER TABLE ext_orders ADD PRIMARY KEY (order_id);
ALTER TABLE ext_products ADD PRIMARY KEY (product_id);
ALTER TABLE ext_promotions ADD PRIMARY KEY (promotion_id);

ALTER TABLE ext_promotions ADD FOREIGN KEY (product_id) REFERENCES ext_products(product_id);
ALTER TABLE ext_order_items ADD FOREIGN KEY (order_id) REFERENCES ext_orders(order_id);
ALTER TABLE ext_customers ADD FOREIGN KEY (customer_id) REFERENCES ext_orders(customer_id);
ALTER TABLE ext_order_items ADD FOREIGN KEY (product_id) REFERENCES ext_products(product_id);

-- 1 Customer segmentation: How many customers are from each region?

SELECT region, count(*)
FROM ext_customers 
GROUP BY region

-- 2 Regional performance: What’s the average order total per region?

SELECT 
	region, 
	avg(o.total_amount) AS average_total
FROM ext_customers c
LEFT JOIN ext_orders o
ON c.customer_id = o.customer_id
GROUP BY region

-- 3 Product mix analysis: Which product categories have the highest average price?

SELECT category, avg(unit_price)
FROM ext_products
GROUP BY category
ORDER BY avg(unit_price) DESC

-- 4 Trend analysis: Find the total revenue generated per month.

SELECT 
	LEFT(order_date, 7),
	avg(total_amount)
FROM ext_orders
GROUP BY LEFT(order_date, 7)
ORDER BY LEFT(order_date, 7)

WITH date_conversion AS ( --  Month of the years
SELECT
	*,
	DATE_PART('month', order_date::DATE) AS months
FROM ext_orders
)
SELECT 
	months,
	AVG(total_amount)
FROM date_conversion
GROUP BY months
ORDER BY months

-- 5 Product performance: List the top 10 products by total sales quantity.

SELECT 
	p.product_name,
	SUM(quantity) AS Sales
FROM ext_products p
JOIN ext_order_items oi
ON p.product_id = oi.product_id
GROUP BY p.product_name
ORDER BY Sales DESC
LIMIT 10

-- 6 Customer loyalty / retention: Which customers placed more than 5 orders in the past 6 months?

SELECT 
	CONCAT(first_name, ' ' ,last_name) AS customer,
	COUNT(order_id) AS purchases
FROM ext_customers c
JOIN ext_orders o
ON c.customer_id = o.customer_id 
WHERE order_date::date > (SELECT MAX(order_date::date) - INTERVAL '6 months' FROM ext_orders)
GROUP BY customer
-- HAVING COUNT(order_id) >= 5
ORDER BY COUNT(order_id) DESC

-- 7 Pricing analysis: Find product categories whose average order item discount is greater than 10%.

SELECT 
    category,
	AVG(oi.discount) AS average_discount
FROM ext_order_items oi 
JOIN ext_products pd ON pd.product_id = oi.product_id 
GROUP BY category
--HAVING AVG(oi.discount) > 0.10
ORDER BY average_discount DESC

-- 8 Regional target checking: Which regions have generated more than $50,000 in total sales?

SELECT 
	region,
	SUM(total_amount) AS total_sales
FROM ext_customers c
JOIN ext_orders o
ON c.customer_id = o.customer_id 
GROUP BY region

-- 9 RFM-style segmentation: Identify customers whose average order value is above the overall average.


SELECT 
	CONCAT(first_name, ' ' ,last_name) AS customer,
	AVG(o.total_amount) AS average_order_value
FROM ext_orders o
JOIN ext_customers c 
ON o.customer_id = c.customer_id 
GROUP BY CONCAT(first_name, ' ' ,last_name)
HAVING AVG(o.total_amount) > (SELECT avg(total_amount) FROM ext_orders) --subquery for overall average
ORDER BY average_order_value DESC

-- 10 Catalog management: Which products have never been sold?

SELECT
	DISTINCT oi.product_id,
	p.product_id
FROM ext_products p
FULL JOIN ext_order_items oi
ON p.product_id = oi.product_id 
--WHERE quantity IS NULL
ORDER BY oi.product_id,p.product_id -- every product has been sold once at least

-- 11 Regional sales by segment: Find the total revenue per category and region for the last quarter, showing only categories with total revenue above $10,000.

SELECT 
	region,
	p.category,
	SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS revenue
FROM ext_orders o
JOIN ext_customers c ON o.customer_id = c.customer_id 
JOIN ext_order_items oi ON oi.order_id = o.order_id
JOIN ext_products p ON oi.product_id = p.product_id 
WHERE order_date::date BETWEEN (SELECT MAX(order_date::date) - INTERVAL '3 months' FROM ext_orders) AND (SELECT MAX(order_date::date) FROM ext_orders o)
GROUP BY region, p.category
HAVING SUM(o.total_amount) > 10000
ORDER BY SUM(o.total_amount) DESC

-- 12 Cross-category affinity: Which customers bought products from more than 3 categories?

SELECT
	CONCAT(first_name, ' ' ,last_name) AS customer,
	COUNT(DISTINCT p.category)
FROM ext_orders o
JOIN ext_customers c ON o.customer_id = c.customer_id 
JOIN ext_order_items oi ON oi.order_id = o.order_id
JOIN ext_products p ON oi.product_id = p.product_id 
GROUP BY CONCAT(first_name, ' ' ,last_name)
HAVING COUNT(DISTINCT p.category) > 3
ORDER BY COUNT(DISTINCT p.category) DESC

-- 13 Promotion performance: Calculate the average discount applied per product category, but only include categories with at least 50 items sold.

SELECT 
	category,
	AVG(oi.discount) AS average_discount
FROM ext_promotions pm
JOIN ext_order_items oi ON pm.product_id = oi.product_id 
JOIN ext_products pd ON pd.product_id = oi.product_id 
GROUP BY category
HAVING SUM(quantity) > 50 
ORDER BY average_discount DESC


-- 14 Identify the top 5 customers who spent the most during an active promotion period.

SELECT 
	CONCAT(c.first_name, ' ' ,c.last_name) AS customer,
	SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS spent
FROM ext_orders o
JOIN ext_customers c ON o.customer_id = c.customer_id 
JOIN ext_order_items oi ON oi.order_id = o.order_id
RIGHT JOIN ext_promotions pm ON oi.product_id = pm.product_id
WHERE o.order_date::date BETWEEN pm.start_date::date AND pm.end_date::date
GROUP BY CONCAT(first_name, ' ' ,last_name)
--HAVING COUNT(*) = 1
ORDER BY SUM(total_amount) DESC
LIMIT 5;

-- 15 Promo ROI : For each promotion, calculate the total incremental revenue (total sales of that product during the promotion period).

SELECT 
	pm.promotion_id,
	product_name,
	SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS total_promo_revenue
FROM ext_orders o
JOIN ext_customers c ON o.customer_id = c.customer_id 
JOIN ext_order_items oi ON oi.order_id = o.order_id
JOIN ext_products pd ON pd.product_id = oi.product_id 
JOIN ext_promotions pm ON oi.product_id = pm.product_id
WHERE round(discount * 100::NUMERIC) = pm.discount_percent AND o.order_date::date BETWEEN pm.start_date::date AND pm.end_date::date
GROUP BY pm.promotion_id, product_name
ORDER BY total_promo_revenue DESC

-- 16 Post-campaign diagnostic: Find products that had a promotion but still generated less than the average sales of their category.

WITH category_avg_revenue AS (
SELECT 
	pd.category,
	AVG(oi.quantity * oi.unit_price * (1 - oi.discount)) AS avg_category_revenue
FROM ext_order_items oi 
JOIN ext_products pd USING (product_id) 
GROUP BY pd.category
)
SELECT 
	pd.category,
	product_name,
	AVG(oi.quantity * oi.unit_price * (1 - oi.discount)) AS total_promo_revenue,
	avg_category_revenue,
	CASE 
		WHEN AVG(oi.quantity * oi.unit_price * (1 - oi.discount)) > avg_category_revenue THEN 'HIGHER'
		WHEN AVG(oi.quantity * oi.unit_price * (1 - oi.discount)) < avg_category_revenue THEN 'LOWER'
	END
FROM ext_orders o 
JOIN ext_order_items oi USING (order_id)
JOIN ext_products pd USING (product_id)
JOIN ext_promotions pm USING (product_id)
JOIN category_avg_revenue USING (category) 
WHERE round(discount * 100::NUMERIC) = pm.discount_percent 
	AND o.order_date::date BETWEEN pm.start_date::date AND pm.end_date::date
GROUP BY product_name, pd.category, avg_category_revenue
ORDER BY total_promo_revenue DESC

-- 17 Trend evaluation: List regions where the average order value increased month over month. Hint: you can use Date_trunc()

WITH MonthlyAOV AS (
SELECT 
	c.region,
	AVG(o.total_amount) AS aov,
	DATE_TRUNC('month', order_date::date) AS month
FROM ext_orders o
JOIN ext_customers c 
ON o.customer_id = c.customer_id 
GROUP BY DATE_TRUNC('month', order_date::date), c.region
ORDER BY month ASC
), CompareAOV AS (
SELECT
    month,
    region,
    aov,
    LAG(aov, 1) OVER (PARTITION BY region ORDER BY month) AS previous_aov
FROM MonthlyAOV
)
SELECT
	TO_CHAR(month::date, 'YYYY-MM'),
    region,
    aov,
    previous_aov
FROM CompareAOV
WHERE aov > previous_aov
ORDER BY region, month

-- 18 Cross-sell / market basket: Find customers who bought both Electronics and Sports products.

WITH electronics_customer AS (
SELECT 
	CONCAT(c.first_name, ' ' ,c.last_name) AS customer,
	COUNT (*) AS itmes
FROM ext_customers c 
JOIN ext_orders o USING (customer_id)
JOIN ext_order_items oi USING (order_id)
JOIN ext_products pd USING (product_id)
WHERE pd.category = 'Electronics'
GROUP BY CONCAT(first_name, ' ' ,last_name)
), sports_customer AS (
SELECT 
	CONCAT(c.first_name, ' ' ,c.last_name) AS customer,
	COUNT (*) AS itmes
FROM ext_customers c 
JOIN ext_orders o USING (customer_id)
JOIN ext_order_items oi USING (order_id)
JOIN ext_products pd USING (product_id)
WHERE pd.category = 'Sports'
GROUP BY CONCAT(first_name, ' ' ,last_name)
)
SELECT 
	customer
FROM electronics_customer
JOIN sports_customer USING (customer)
GROUP BY customer

-- 19 Market penetration: Compute the total number of unique customers per category and identify categories that have at least 40 unique buyers.

SELECT
	category,
	COUNT(DISTINCT customer_id) AS unique_customers
FROM ext_order_items oi 
JOIN ext_orders o USING (order_id)
JOIN ext_products USING (product_id)
GROUP BY category

-- 20 Pricing / margin impact: Find the most discounted products (by total discount amount applied) in each category.

WITH agg_discount AS (
SELECT 
	category,
	product_name,
	ROUND(SUM(discount * oi.unit_price)::NUMERIC,2) AS saved_money
FROM ext_order_items oi 
JOIN ext_orders o USING (order_id)
JOIN ext_products USING (product_id)
GROUP BY category, product_name
ORDER BY saved_money DESC
)
SELECT 
	*
FROM (
	SELECT 
		*, 
		(RANK() OVER (PARTITION BY category ORDER BY saved_money DESC)) AS discount_rank
	FROM agg_discount
	) t
WHERE t.discount_rank = 1
ORDER BY saved_money DESC

