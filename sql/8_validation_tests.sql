USE EcommerceDW;
GO
SET NOCOUNT ON;

DECLARE @Batch INT = (SELECT MAX(BatchID) FROM etl.BatchLog WHERE Status = 'Succeeded');
DECLARE @RejectedItems INT = (SELECT COUNT(*) FROM etl.DQ_Log WHERE BatchID = @Batch AND Severity = 'REJECT' AND SourceTable = 'OrderItems');

CREATE TABLE #t (TestNo INT IDENTITY(1,1), Category VARCHAR(30), TestName VARCHAR(120), Expected DECIMAL(18,2), Actual DECIMAL(18,2));

---------------------------------------------------------------
-- A. RECORD COUNTS: source vs target
---------------------------------------------------------------
INSERT INTO #t (Category, TestName, Expected, Actual) VALUES
('Row count', 'Customers  : OLTP vs DimCustomer (excl. Unknown)',
   (SELECT COUNT(*) FROM EcommerceOLTP.dbo.Customers),      (SELECT COUNT(*) FROM dwh.DimCustomer      WHERE CustomerKey      <> -1)),
('Row count', 'Products   : OLTP vs DimProduct (excl. Unknown)',
   (SELECT COUNT(*) FROM EcommerceOLTP.dbo.Products),       (SELECT COUNT(*) FROM dwh.DimProduct       WHERE ProductKey       <> -1)),
('Row count', 'Statuses   : OLTP vs DimOrderStatus (excl. Unknown)',
   (SELECT COUNT(*) FROM EcommerceOLTP.dbo.OrderStatuses),  (SELECT COUNT(*) FROM dwh.DimOrderStatus   WHERE OrderStatusKey   <> -1)),
('Row count', 'Payments   : OLTP vs DimPaymentMethod (excl. Unknown)',
   (SELECT COUNT(*) FROM EcommerceOLTP.dbo.PaymentMethods), (SELECT COUNT(*) FROM dwh.DimPaymentMethod WHERE PaymentMethodKey <> -1)),
('Row count', 'Cities     : OLTP vs DimShippingCity (excl. Unknown)',
   (SELECT COUNT(*) FROM EcommerceOLTP.dbo.Cities),         (SELECT COUNT(*) FROM dwh.DimShippingCity  WHERE ShippingCityKey  <> -1)),
('Row count', 'OrderItems : OLTP minus rejected vs FactSales',
   (SELECT COUNT(*) FROM EcommerceOLTP.dbo.OrderItems) - @RejectedItems, (SELECT COUNT(*) FROM dwh.FactSales)),
('Row count', 'Orders     : OLTP vs DISTINCT OrderID in FactSales',
   (SELECT COUNT(*) FROM EcommerceOLTP.dbo.Orders),         (SELECT COUNT(DISTINCT OrderID) FROM dwh.FactSales)),
('Row count', 'Staging    : OLTP OrderItems vs stg.OrderItems',
   (SELECT COUNT(*) FROM EcommerceOLTP.dbo.OrderItems),     (SELECT COUNT(*) FROM stg.OrderItems));

---------------------------------------------------------------
-- B. PRIMARY KEY / BUSINESS KEY UNIQUENESS (expected 0 duplicates)
---------------------------------------------------------------
INSERT INTO #t (Category, TestName, Expected, Actual) VALUES
('PK unique', 'DimCustomer duplicate CustomerID',        0, (SELECT COUNT(*) FROM (SELECT CustomerID      FROM dwh.DimCustomer      GROUP BY CustomerID      HAVING COUNT(*) > 1) x)),
('PK unique', 'DimProduct duplicate ProductID',          0, (SELECT COUNT(*) FROM (SELECT ProductID       FROM dwh.DimProduct       GROUP BY ProductID       HAVING COUNT(*) > 1) x)),
('PK unique', 'DimOrderStatus duplicate StatusID',       0, (SELECT COUNT(*) FROM (SELECT StatusID        FROM dwh.DimOrderStatus   GROUP BY StatusID        HAVING COUNT(*) > 1) x)),
('PK unique', 'DimPaymentMethod duplicate MethodID',     0, (SELECT COUNT(*) FROM (SELECT PaymentMethodID FROM dwh.DimPaymentMethod GROUP BY PaymentMethodID HAVING COUNT(*) > 1) x)),
('PK unique', 'DimShippingCity duplicate CityID',        0, (SELECT COUNT(*) FROM (SELECT CityID          FROM dwh.DimShippingCity  GROUP BY CityID          HAVING COUNT(*) > 1) x)),
('PK unique', 'DimDate duplicate FullDate',              0, (SELECT COUNT(*) FROM (SELECT FullDate        FROM dwh.DimDate          GROUP BY FullDate        HAVING COUNT(*) > 1) x)),
('Grain',     'FactSales duplicate OrderItemID (grain check)', 0, (SELECT COUNT(*) FROM (SELECT OrderItemID FROM dwh.FactSales     GROUP BY OrderItemID     HAVING COUNT(*) > 1) x));

---------------------------------------------------------------
-- C. FOREIGN KEY RELATIONSHIPS: fact rows without a matching dimension row (expected 0)
---------------------------------------------------------------
INSERT INTO #t (Category, TestName, Expected, Actual) VALUES
('FK valid', 'FactSales -> DimDate orphans',          0, (SELECT COUNT(*) FROM dwh.FactSales f LEFT JOIN dwh.DimDate d          ON d.DateKey          = f.DateKey          WHERE d.DateKey          IS NULL)),
('FK valid', 'FactSales -> DimCustomer orphans',      0, (SELECT COUNT(*) FROM dwh.FactSales f LEFT JOIN dwh.DimCustomer d      ON d.CustomerKey      = f.CustomerKey      WHERE d.CustomerKey      IS NULL)),
('FK valid', 'FactSales -> DimProduct orphans',       0, (SELECT COUNT(*) FROM dwh.FactSales f LEFT JOIN dwh.DimProduct d       ON d.ProductKey       = f.ProductKey       WHERE d.ProductKey       IS NULL)),
('FK valid', 'FactSales -> DimOrderStatus orphans',   0, (SELECT COUNT(*) FROM dwh.FactSales f LEFT JOIN dwh.DimOrderStatus d   ON d.OrderStatusKey   = f.OrderStatusKey   WHERE d.OrderStatusKey   IS NULL)),
('FK valid', 'FactSales -> DimPaymentMethod orphans', 0, (SELECT COUNT(*) FROM dwh.FactSales f LEFT JOIN dwh.DimPaymentMethod d ON d.PaymentMethodKey = f.PaymentMethodKey WHERE d.PaymentMethodKey IS NULL)),
('FK valid', 'FactSales -> DimShippingCity orphans',  0, (SELECT COUNT(*) FROM dwh.FactSales f LEFT JOIN dwh.DimShippingCity d  ON d.ShippingCityKey  = f.ShippingCityKey  WHERE d.ShippingCityKey  IS NULL)),
('FK valid', 'FactSales rows pointing to an Unknown (-1) member', 0,
   (SELECT COUNT(*) FROM dwh.FactSales WHERE CustomerKey = -1 OR ProductKey = -1 OR OrderStatusKey = -1 OR PaymentMethodKey = -1 OR ShippingCityKey = -1));

---------------------------------------------------------------
-- D. SALES CALCULATIONS AND TOTALS
---------------------------------------------------------------
INSERT INTO #t (Category, TestName, Expected, Actual) VALUES
('Sales calc', 'Fact rows where LineTotal <> Quantity x UnitPriceAtSale', 0,
   (SELECT COUNT(*) FROM dwh.FactSales WHERE ABS(LineTotal - Quantity * UnitPriceAtSale) > 0.01)),
('Sales total', 'Total sales (all statuses): OLTP vs FactSales',
   (SELECT SUM(LineTotal) FROM EcommerceOLTP.dbo.OrderItems), (SELECT SUM(LineTotal) FROM dwh.FactSales)),
('Sales total', 'Completed sales: OLTP vs FactSales',
   (SELECT SUM(i.LineTotal) FROM EcommerceOLTP.dbo.OrderItems i
      JOIN EcommerceOLTP.dbo.Orders o ON o.OrderID = i.OrderID
      JOIN EcommerceOLTP.dbo.OrderStatuses s ON s.StatusID = o.StatusID WHERE s.StatusName = 'Completed'),
   (SELECT SUM(f.LineTotal) FROM dwh.FactSales f JOIN dwh.DimOrderStatus s ON s.OrderStatusKey = f.OrderStatusKey WHERE s.IsCompleted = 1)),
('Sales total', 'Total quantity sold: OLTP vs FactSales',
   (SELECT SUM(Quantity) FROM EcommerceOLTP.dbo.OrderItems), (SELECT SUM(Quantity) FROM dwh.FactSales)),
('Sales total', 'Cancelled orders: OLTP vs FactSales (distinct orders)',
   (SELECT COUNT(*) FROM EcommerceOLTP.dbo.Orders o JOIN EcommerceOLTP.dbo.OrderStatuses s ON s.StatusID = o.StatusID WHERE s.StatusName = 'Cancelled'),
   (SELECT COUNT(DISTINCT f.OrderID) FROM dwh.FactSales f JOIN dwh.DimOrderStatus s ON s.OrderStatusKey = f.OrderStatusKey WHERE s.IsCancelled = 1));

---------------------------------------------------------------
-- E. REJECTED RECORDS (expected 0 for this dataset)
---------------------------------------------------------------
INSERT INTO #t (Category, TestName, Expected, Actual) VALUES
('Rejected', 'Rejected order items in the last successful batch', 0, @RejectedItems);

-- ---------- RESULT 1: all tests ----------
SELECT TestNo, Category, TestName, Expected, Actual,
       CASE WHEN Expected = Actual THEN 'PASS' ELSE 'FAIL' END AS Result
FROM #t ORDER BY TestNo;

-- ---------- RESULT 2: summary ----------
SELECT SUM(CASE WHEN Expected = Actual THEN 1 ELSE 0 END) AS Passed,
       SUM(CASE WHEN Expected <> Actual THEN 1 ELSE 0 END) AS Failed,
       COUNT(*) AS TotalTests
FROM #t;

DROP TABLE #t;

-- ---------- RESULT 3: rejected / fixed / warning records of the last batch ----------
SELECT Severity, SourceTable, IssueType, COUNT(*) AS Cnt
FROM etl.DQ_Log
WHERE BatchID = @Batch
GROUP BY Severity, SourceTable, IssueType
ORDER BY Severity, SourceTable, IssueType;

-- ---------- RESULT 4: accuracy spot check - source row vs warehouse row (should match column by column) ----------
SELECT i.OrderItemID,
       o.OrderID, o.OrderDate,           dd.FullDate           AS DW_Date,
       s.StatusName,                     st.StatusName         AS DW_Status,
       i.Quantity,                       f.Quantity            AS DW_Qty,
       i.LineTotal,                      f.LineTotal           AS DW_LineTotal
FROM EcommerceOLTP.dbo.OrderItems i
JOIN EcommerceOLTP.dbo.Orders o         ON o.OrderID = i.OrderID
JOIN EcommerceOLTP.dbo.OrderStatuses s  ON s.StatusID = o.StatusID
JOIN dwh.FactSales f                    ON f.OrderItemID = i.OrderItemID
JOIN dwh.DimDate dd                     ON dd.DateKey = f.DateKey
JOIN dwh.DimOrderStatus st              ON st.OrderStatusKey = f.OrderStatusKey
WHERE i.OrderItemID IN (1, 250, 665, 1000, 1330)
ORDER BY i.OrderItemID;
GO
