
USE EcommerceDW;
GO

CREATE OR ALTER FUNCTION etl.fn_CleanText (@s NVARCHAR(4000))
RETURNS NVARCHAR(4000)
AS
BEGIN
    RETURN NULLIF(LTRIM(RTRIM(
        REPLACE(REPLACE(REPLACE(REPLACE(@s, CHAR(9), N' '), N' ', N'<>'), N'><', N''), N'<>', N' ')
    )), N'');
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Transform
    @BatchID INT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Customers', CAST(CustomerID AS VARCHAR(100)), 'DUPLICATE_KEY', 'FIXED', N'Duplicate business key in staging; one row kept'
    FROM stg.Customers GROUP BY CustomerID HAVING COUNT(*) > 1;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Products', CAST(ProductID AS VARCHAR(100)), 'DUPLICATE_KEY', 'FIXED', N'Duplicate business key in staging; one row kept'
    FROM stg.Products GROUP BY ProductID HAVING COUNT(*) > 1;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Orders', CAST(OrderID AS VARCHAR(100)), 'DUPLICATE_KEY', 'FIXED', N'Duplicate business key in staging; one row kept'
    FROM stg.Orders GROUP BY OrderID HAVING COUNT(*) > 1;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'OrderItems', CAST(OrderItemID AS VARCHAR(100)), 'DUPLICATE_KEY', 'FIXED', N'Duplicate business key in staging; one row kept'
    FROM stg.OrderItems GROUP BY OrderItemID HAVING COUNT(*) > 1;

    ---------------------------------------------------------------
    -- 1. CITY (lookup: Cities + Countries). Used by BOTH roles:
    --    customer home city (DimCustomer) and order shipping city (DimShippingCity)
    ---------------------------------------------------------------
    IF OBJECT_ID(N'tfm.City', N'U') IS NOT NULL DROP TABLE tfm.City;

    WITH ci AS (
        SELECT CityID, CityName, CountryID,
               ROW_NUMBER() OVER (PARTITION BY CityID ORDER BY ETL_ExtractDate DESC) AS rn
        FROM stg.Cities
    ), co AS (
        SELECT CountryID, CountryName,
               ROW_NUMBER() OVER (PARTITION BY CountryID ORDER BY ETL_ExtractDate DESC) AS rn
        FROM stg.Countries
    )
    SELECT ci.CityID,
           ISNULL(etl.fn_CleanText(ci.CityName), N'Unknown')    AS CityName,
           ISNULL(etl.fn_CleanText(co.CountryName), N'Unknown') AS CountryName
    INTO tfm.City
    FROM ci
    LEFT JOIN co ON co.CountryID = ci.CountryID AND co.rn = 1
    WHERE ci.rn = 1;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Cities', CAST(CityID AS VARCHAR(100)), 'COUNTRY_NOT_FOUND', 'WARNING', N'City has no matching country; set to Unknown'
    FROM tfm.City WHERE CountryName = N'Unknown';

    ---------------------------------------------------------------
    -- 2. CUSTOMER: clean text, NULL handling, lookup of home city/country
    ---------------------------------------------------------------
    IF OBJECT_ID(N'tfm.Customer', N'U') IS NOT NULL DROP TABLE tfm.Customer;

    WITH c AS (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY CustomerID ORDER BY ETL_ExtractDate DESC) AS rn
        FROM stg.Customers
    )
    SELECT c.CustomerID,
           ISNULL(etl.fn_CleanText(c.CustomerName), N'Unknown')      AS CustomerName,
           ISNULL(LOWER(etl.fn_CleanText(c.Email)), N'N/A')          AS Email,
           ISNULL(etl.fn_CleanText(c.Phone), N'N/A')                 AS Phone,
           CAST(c.RegistrationDate AS DATE)                          AS RegistrationDate,
           ISNULL(ct.CityName, N'Unknown')                           AS HomeCityName,
           ISNULL(ct.CountryName, N'Unknown')                        AS HomeCountryName
    INTO tfm.Customer
    FROM c
    LEFT JOIN tfm.City ct ON ct.CityID = c.CityID
    WHERE c.rn = 1;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Customers', CAST(CustomerID AS VARCHAR(100)), 'MISSING_EMAIL', 'FIXED', N'NULL/blank email replaced with N/A'
    FROM stg.Customers WHERE etl.fn_CleanText(Email) IS NULL;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Customers', CAST(CustomerID AS VARCHAR(100)), 'MISSING_PHONE', 'FIXED', N'NULL/blank phone replaced with N/A'
    FROM stg.Customers WHERE etl.fn_CleanText(Phone) IS NULL;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Customers', CAST(CustomerID AS VARCHAR(100)), 'CITY_NOT_FOUND', 'WARNING', N'Home city not found; set to Unknown'
    FROM tfm.Customer WHERE HomeCityName = N'Unknown';

    ---------------------------------------------------------------
    -- 3. PRODUCT: clean text, category lookup, enrichment (PriceBand, ProductStatus)
    ---------------------------------------------------------------
    IF OBJECT_ID(N'tfm.Product', N'U') IS NOT NULL DROP TABLE tfm.Product;

    WITH p AS (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY ProductID ORDER BY ETL_ExtractDate DESC) AS rn
        FROM stg.Products
    ), cat AS (
        SELECT CategoryID, CategoryName,
               ROW_NUMBER() OVER (PARTITION BY CategoryID ORDER BY ETL_ExtractDate DESC) AS rn
        FROM stg.Categories
    )
    SELECT p.ProductID,
           ISNULL(etl.fn_CleanText(p.ProductName), N'Unknown')       AS ProductName,
           p.CategoryID,
           ISNULL(etl.fn_CleanText(cat.CategoryName), N'Unknown')    AS CategoryName,
           CAST(ISNULL(p.CurrentUnitPrice, 0) AS DECIMAL(12,2))      AS CurrentUnitPrice,
           CAST(CASE WHEN ISNULL(p.CurrentUnitPrice, 0) < 500  THEN N'Low'
                     WHEN p.CurrentUnitPrice            < 2000 THEN N'Medium'
                     ELSE N'High' END AS NVARCHAR(10))               AS PriceBand,
           CAST(ISNULL(p.IsActive, 0) AS BIT)                        AS IsActive,
           CAST(CASE WHEN p.IsActive = 1 THEN N'Active' ELSE N'Inactive' END AS NVARCHAR(10)) AS ProductStatus
    INTO tfm.Product
    FROM p
    LEFT JOIN cat ON cat.CategoryID = p.CategoryID AND cat.rn = 1
    WHERE p.rn = 1;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Products', CAST(ProductID AS VARCHAR(100)), 'CATEGORY_NOT_FOUND', 'WARNING', N'Category not found; set to Unknown'
    FROM tfm.Product WHERE CategoryName = N'Unknown';

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Products', CAST(ProductID AS VARCHAR(100)), 'NON_POSITIVE_PRICE', 'WARNING', N'CurrentUnitPrice is zero or negative; row kept'
    FROM tfm.Product WHERE CurrentUnitPrice <= 0;

    ---------------------------------------------------------------
    -- 4. ORDER STATUS: clean + business flags (IsCompleted / IsCancelled)
    ---------------------------------------------------------------
    IF OBJECT_ID(N'tfm.OrderStatus', N'U') IS NOT NULL DROP TABLE tfm.OrderStatus;

    WITH s AS (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY StatusID ORDER BY ETL_ExtractDate DESC) AS rn
        FROM stg.OrderStatuses
    )
    SELECT s.StatusID,
           ISNULL(x.nm, N'Unknown') AS StatusName,
           CAST(CASE WHEN LOWER(x.nm) = N'completed' THEN 1 ELSE 0 END AS BIT) AS IsCompleted,
           CAST(CASE WHEN LOWER(x.nm) = N'cancelled' THEN 1 ELSE 0 END AS BIT) AS IsCancelled
    INTO tfm.OrderStatus
    FROM s
    CROSS APPLY (SELECT etl.fn_CleanText(s.StatusName) AS nm) x
    WHERE s.rn = 1;

    ---------------------------------------------------------------
    -- 5. PAYMENT METHOD: clean + enrichment (PaymentType)
    ---------------------------------------------------------------
    IF OBJECT_ID(N'tfm.PaymentMethod', N'U') IS NOT NULL DROP TABLE tfm.PaymentMethod;

    WITH m AS (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY PaymentMethodID ORDER BY ETL_ExtractDate DESC) AS rn
        FROM stg.PaymentMethods
    )
    SELECT m.PaymentMethodID,
           ISNULL(x.nm, N'Unknown') AS PaymentMethodName,
           CAST(CASE WHEN LOWER(x.nm) LIKE N'%cash%' THEN N'Cash'
                     WHEN LOWER(x.nm) LIKE N'%card%' THEN N'Card'
                     ELSE N'Digital' END AS NVARCHAR(10)) AS PaymentType
    INTO tfm.PaymentMethod
    FROM m
    CROSS APPLY (SELECT etl.fn_CleanText(m.MethodName) AS nm) x
    WHERE m.rn = 1;

    ---------------------------------------------------------------
    -- 6. SHIPPING CITY (role-playing use of Cities): + IsDomestic enrichment
    ---------------------------------------------------------------
    IF OBJECT_ID(N'tfm.ShippingCity', N'U') IS NOT NULL DROP TABLE tfm.ShippingCity;

    SELECT CityID, CityName, CountryName,
           CAST(CASE WHEN CountryName = N'Egypt' THEN 1 ELSE 0 END AS BIT) AS IsDomestic
    INTO tfm.ShippingCity
    FROM tfm.City;

    ---------------------------------------------------------------
    -- 7. ORDER LINES: join OrderItems + Orders, derive values, validate
    ---------------------------------------------------------------
    IF OBJECT_ID(N'tfm.OrderLine', N'U') IS NOT NULL DROP TABLE tfm.OrderLine;

    WITH o AS (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY OrderID ORDER BY ETL_ExtractDate DESC) AS rn
        FROM stg.Orders
    ), i AS (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY OrderItemID ORDER BY ETL_ExtractDate DESC) AS rn
        FROM stg.OrderItems
    )
    SELECT i.OrderItemID,
           i.OrderID,
           o.OrderID                                                    AS SrcOrderID,   -- NULL = order not found
           i.ProductID,
           i.Quantity,
           i.UnitPriceAtSale,
           i.LineTotal,
           CAST(i.Quantity * i.UnitPriceAtSale AS DECIMAL(12,2))        AS CalcLineTotal, -- derived value
           o.CustomerID,
           CAST(o.OrderDate AS DATE)                                    AS OrderDate,
           CAST(CONVERT(CHAR(8), o.OrderDate, 112) AS INT)              AS DateKey,
           o.StatusID,
           o.PaymentMethodID,
           o.ShippingCityID,
           CAST(1 AS BIT)                                               AS IsValid,
           CAST(NULL AS NVARCHAR(100))                                  AS RejectReason
    INTO tfm.OrderLine
    FROM i
    LEFT JOIN o ON o.OrderID = i.OrderID AND o.rn = 1
    WHERE i.rn = 1;

    -- Validation: the FIRST failing rule becomes the reject reason
    UPDATE l
    SET RejectReason = CASE
        WHEN l.SrcOrderID IS NULL                                   THEN N'ORDER_NOT_FOUND'
        WHEN l.OrderDate IS NULL                                    THEN N'INVALID_ORDER_DATE'
        WHEN l.Quantity IS NULL OR l.Quantity <= 0                  THEN N'INVALID_QUANTITY'
        WHEN l.UnitPriceAtSale < 0 OR l.LineTotal < 0               THEN N'NEGATIVE_AMOUNT'
        WHEN ABS(l.LineTotal - l.CalcLineTotal) > 0.01              THEN N'LINETOTAL_MISMATCH'
        WHEN NOT EXISTS (SELECT 1 FROM tfm.Customer      x WHERE x.CustomerID      = l.CustomerID)      THEN N'CUSTOMER_NOT_FOUND'
        WHEN NOT EXISTS (SELECT 1 FROM tfm.Product       x WHERE x.ProductID       = l.ProductID)       THEN N'PRODUCT_NOT_FOUND'
        WHEN NOT EXISTS (SELECT 1 FROM tfm.OrderStatus   x WHERE x.StatusID        = l.StatusID)        THEN N'STATUS_NOT_FOUND'
        WHEN NOT EXISTS (SELECT 1 FROM tfm.PaymentMethod x WHERE x.PaymentMethodID = l.PaymentMethodID) THEN N'PAYMENT_METHOD_NOT_FOUND'
        WHEN NOT EXISTS (SELECT 1 FROM tfm.ShippingCity  x WHERE x.CityID          = l.ShippingCityID)  THEN N'SHIPPING_CITY_NOT_FOUND'
        ELSE NULL END
    FROM tfm.OrderLine l;

    UPDATE tfm.OrderLine SET IsValid = 0 WHERE RejectReason IS NOT NULL;

    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'OrderItems', CAST(OrderItemID AS VARCHAR(100)), RejectReason, 'REJECT', N'Row excluded from FactSales'
    FROM tfm.OrderLine WHERE IsValid = 0;

    -- Business-rule warning (row is kept): order placed before the customer registered
    INSERT INTO etl.DQ_Log (BatchID, SourceTable, SourceKey, IssueType, Severity, Details)
    SELECT @BatchID, 'Orders', CAST(l.OrderID AS VARCHAR(100)), 'ORDER_BEFORE_REGISTRATION', 'WARNING',
           N'OrderDate is earlier than the customer RegistrationDate; row kept'
    FROM (SELECT DISTINCT OrderID, CustomerID, OrderDate FROM tfm.OrderLine WHERE IsValid = 1) l
    JOIN tfm.Customer c ON c.CustomerID = l.CustomerID
    WHERE c.RegistrationDate IS NOT NULL AND l.OrderDate < c.RegistrationDate;
END;
GO
