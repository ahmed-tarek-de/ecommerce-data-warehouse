
USE EcommerceDW;
GO

-- Q1. Monthly completed sales amount
SELECT d.YearNumber, d.MonthNumber, d.MonthName,
       COUNT(DISTINCT f.OrderID) AS CompletedOrders,
       SUM(f.LineTotal)          AS CompletedSales
FROM dwh.FactSales f
JOIN dwh.DimDate d         ON d.DateKey = f.DateKey
JOIN dwh.DimOrderStatus s  ON s.OrderStatusKey = f.OrderStatusKey
WHERE s.IsCompleted = 1
GROUP BY d.YearNumber, d.MonthNumber, d.MonthName
ORDER BY d.YearNumber, d.MonthNumber;
GO

-- Q2. Product categories with the highest sales
SELECT RANK() OVER (ORDER BY SUM(f.LineTotal) DESC) AS SalesRank,
       p.CategoryName,
       SUM(f.LineTotal) AS CompletedSales,
       CAST(100.0 * SUM(f.LineTotal) / SUM(SUM(f.LineTotal)) OVER () AS DECIMAL(5,2)) AS PctOfSales
FROM dwh.FactSales f
JOIN dwh.DimProduct p      ON p.ProductKey = f.ProductKey
JOIN dwh.DimOrderStatus s  ON s.OrderStatusKey = f.OrderStatusKey
WHERE s.IsCompleted = 1
GROUP BY p.CategoryName
ORDER BY CompletedSales DESC;
GO

-- Q3. Top 10 customers by sales value (grouped by CustomerKey: several customers share the same name)
SELECT TOP (10)
       c.CustomerKey, c.CustomerID, c.CustomerName, c.HomeCityName, c.HomeCountryName,
       COUNT(DISTINCT f.OrderID) AS CompletedOrders,
       SUM(f.LineTotal)          AS CompletedSales
FROM dwh.FactSales f
JOIN dwh.DimCustomer c     ON c.CustomerKey = f.CustomerKey
JOIN dwh.DimOrderStatus s  ON s.OrderStatusKey = f.OrderStatusKey
WHERE s.IsCompleted = 1
GROUP BY c.CustomerKey, c.CustomerID, c.CustomerName, c.HomeCityName, c.HomeCountryName
ORDER BY CompletedSales DESC;
GO

-- Q4. Shipping cities with the highest sales (uses the SHIPPING city, not the customer's home city)
SELECT TOP (10)
       sc.CityName AS ShippingCity, sc.CountryName AS ShippingCountry,
       COUNT(DISTINCT f.OrderID) AS CompletedOrders,
       SUM(f.LineTotal)          AS CompletedSales
FROM dwh.FactSales f
JOIN dwh.DimShippingCity sc ON sc.ShippingCityKey = f.ShippingCityKey
JOIN dwh.DimOrderStatus s   ON s.OrderStatusKey = f.OrderStatusKey
WHERE s.IsCompleted = 1
GROUP BY sc.CityName, sc.CountryName
ORDER BY CompletedSales DESC;
GO

-- Q5. Products that sell the most units
SELECT TOP (10)
       p.ProductID, p.ProductName, p.CategoryName,
       SUM(f.Quantity) AS UnitsSold
FROM dwh.FactSales f
JOIN dwh.DimProduct p      ON p.ProductKey = f.ProductKey
JOIN dwh.DimOrderStatus s  ON s.OrderStatusKey = f.OrderStatusKey
WHERE s.IsCompleted = 1
GROUP BY p.ProductID, p.ProductName, p.CategoryName
ORDER BY UnitsSold DESC, p.ProductName;
GO

-- Q6. Payment methods used most frequently (distinct orders, all statuses)
SELECT RANK() OVER (ORDER BY COUNT(DISTINCT f.OrderID) DESC) AS UsageRank,
       pm.PaymentMethodName, pm.PaymentType,
       COUNT(DISTINCT f.OrderID) AS OrdersCount,
       CAST(100.0 * COUNT(DISTINCT f.OrderID)
            / (SELECT COUNT(DISTINCT OrderID) FROM dwh.FactSales) AS DECIMAL(5,2)) AS PctOfOrders
FROM dwh.FactSales f
JOIN dwh.DimPaymentMethod pm ON pm.PaymentMethodKey = f.PaymentMethodKey
GROUP BY pm.PaymentMethodName, pm.PaymentType
ORDER BY OrdersCount DESC;
GO

-- Q7. Order cancellation rate (overall, then by month)
SELECT COUNT(DISTINCT f.OrderID) AS TotalOrders,
       COUNT(DISTINCT CASE WHEN s.IsCancelled = 1 THEN f.OrderID END) AS CancelledOrders,
       CAST(100.0 * COUNT(DISTINCT CASE WHEN s.IsCancelled = 1 THEN f.OrderID END)
            / COUNT(DISTINCT f.OrderID) AS DECIMAL(5,2)) AS CancellationRatePct
FROM dwh.FactSales f
JOIN dwh.DimOrderStatus s ON s.OrderStatusKey = f.OrderStatusKey;

SELECT d.YearNumber, d.MonthNumber, d.MonthName,
       COUNT(DISTINCT f.OrderID) AS TotalOrders,
       COUNT(DISTINCT CASE WHEN s.IsCancelled = 1 THEN f.OrderID END) AS CancelledOrders,
       CAST(100.0 * COUNT(DISTINCT CASE WHEN s.IsCancelled = 1 THEN f.OrderID END)
            / COUNT(DISTINCT f.OrderID) AS DECIMAL(5,2)) AS CancellationRatePct
FROM dwh.FactSales f
JOIN dwh.DimDate d        ON d.DateKey = f.DateKey
JOIN dwh.DimOrderStatus s ON s.OrderStatusKey = f.OrderStatusKey
GROUP BY d.YearNumber, d.MonthNumber, d.MonthName
ORDER BY d.YearNumber, d.MonthNumber;
GO
