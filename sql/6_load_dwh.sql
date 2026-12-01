
USE EcommerceDW;
GO

CREATE OR ALTER PROCEDURE etl.usp_Load_Dimensions
    @BatchID INT
AS
BEGIN
    SET NOCOUNT ON;

    ---------------------------------------------------------------
    -- DimDate: generate every day of the years covered by the orders
    ---------------------------------------------------------------
    DECLARE @start DATE, @end DATE;
    SELECT @start = DATEFROMPARTS(YEAR(MIN(OrderDate)), 1, 1),
           @end   = DATEFROMPARTS(YEAR(MAX(OrderDate)), 12, 31)
    FROM tfm.OrderLine
    WHERE OrderDate IS NOT NULL;

    IF @start IS NOT NULL
    BEGIN
        WITH d AS (
            SELECT @start AS dt
            UNION ALL
            SELECT DATEADD(DAY, 1, dt) FROM d WHERE dt < @end
        )
        INSERT INTO dwh.DimDate (DateKey, FullDate, DayOfMonth, DayName, DayOfWeekNumber, IsWeekend,
                                 MonthNumber, MonthName, YearMonth, QuarterNumber, QuarterName, YearNumber)
        SELECT CAST(CONVERT(CHAR(8), d.dt, 112) AS INT),
               d.dt,
               DAY(d.dt),
               CHOOSE(x.dow, N'Monday', N'Tuesday', N'Wednesday', N'Thursday', N'Friday', N'Saturday', N'Sunday'),
               x.dow,
               CAST(CASE WHEN x.dow >= 6 THEN 1 ELSE 0 END AS BIT),
               MONTH(d.dt),
               CHOOSE(MONTH(d.dt), N'January', N'February', N'March', N'April', N'May', N'June',
                                   N'July', N'August', N'September', N'October', N'November', N'December'),
               CONVERT(CHAR(7), d.dt, 120),
               DATEPART(QUARTER, d.dt),
               CONCAT(N'Q', DATEPART(QUARTER, d.dt)),
               YEAR(d.dt)
        FROM d
        CROSS APPLY (SELECT (DATEDIFF(DAY, '19000101', d.dt) % 7) + 1 AS dow) x   -- 1900-01-01 was a Monday
        WHERE NOT EXISTS (SELECT 1 FROM dwh.DimDate z WHERE z.FullDate = d.dt)
        OPTION (MAXRECURSION 0);
    END;

    ---------------------------------------------------------------
    -- DimCustomer
    ---------------------------------------------------------------
    UPDATE d
    SET CustomerName = s.CustomerName, Email = s.Email, Phone = s.Phone,
        RegistrationDate = s.RegistrationDate, HomeCityName = s.HomeCityName, HomeCountryName = s.HomeCountryName,
        ETL_BatchID = @BatchID, ETL_UpdateDate = SYSDATETIME()
    FROM dwh.DimCustomer d
    JOIN tfm.Customer s ON s.CustomerID = d.CustomerID
    WHERE d.CustomerKey <> -1
      AND (d.CustomerName <> s.CustomerName OR d.Email <> s.Email OR d.Phone <> s.Phone
           OR ISNULL(d.RegistrationDate, '19000101') <> ISNULL(s.RegistrationDate, '19000101')
           OR d.HomeCityName <> s.HomeCityName OR d.HomeCountryName <> s.HomeCountryName);

    INSERT INTO dwh.DimCustomer (CustomerID, CustomerName, Email, Phone, RegistrationDate, HomeCityName, HomeCountryName, ETL_BatchID)
    SELECT s.CustomerID, s.CustomerName, s.Email, s.Phone, s.RegistrationDate, s.HomeCityName, s.HomeCountryName, @BatchID
    FROM tfm.Customer s
    WHERE NOT EXISTS (SELECT 1 FROM dwh.DimCustomer d WHERE d.CustomerID = s.CustomerID);

    ---------------------------------------------------------------
    -- DimProduct
    ---------------------------------------------------------------
    UPDATE d
    SET ProductName = s.ProductName, CategoryID = s.CategoryID, CategoryName = s.CategoryName,
        CurrentUnitPrice = s.CurrentUnitPrice, PriceBand = s.PriceBand, IsActive = s.IsActive, ProductStatus = s.ProductStatus,
        ETL_BatchID = @BatchID, ETL_UpdateDate = SYSDATETIME()
    FROM dwh.DimProduct d
    JOIN tfm.Product s ON s.ProductID = d.ProductID
    WHERE d.ProductKey <> -1
      AND (d.ProductName <> s.ProductName OR ISNULL(d.CategoryID, -1) <> ISNULL(s.CategoryID, -1)
           OR d.CategoryName <> s.CategoryName OR d.CurrentUnitPrice <> s.CurrentUnitPrice
           OR d.PriceBand <> s.PriceBand OR d.IsActive <> s.IsActive);

    INSERT INTO dwh.DimProduct (ProductID, ProductName, CategoryID, CategoryName, CurrentUnitPrice, PriceBand, IsActive, ProductStatus, ETL_BatchID)
    SELECT s.ProductID, s.ProductName, s.CategoryID, s.CategoryName, s.CurrentUnitPrice, s.PriceBand, s.IsActive, s.ProductStatus, @BatchID
    FROM tfm.Product s
    WHERE NOT EXISTS (SELECT 1 FROM dwh.DimProduct d WHERE d.ProductID = s.ProductID);

    ---------------------------------------------------------------
    -- DimOrderStatus
    ---------------------------------------------------------------
    UPDATE d
    SET StatusName = s.StatusName, IsCompleted = s.IsCompleted, IsCancelled = s.IsCancelled,
        ETL_BatchID = @BatchID, ETL_UpdateDate = SYSDATETIME()
    FROM dwh.DimOrderStatus d
    JOIN tfm.OrderStatus s ON s.StatusID = d.StatusID
    WHERE d.OrderStatusKey <> -1
      AND (d.StatusName <> s.StatusName OR d.IsCompleted <> s.IsCompleted OR d.IsCancelled <> s.IsCancelled);

    INSERT INTO dwh.DimOrderStatus (StatusID, StatusName, IsCompleted, IsCancelled, ETL_BatchID)
    SELECT s.StatusID, s.StatusName, s.IsCompleted, s.IsCancelled, @BatchID
    FROM tfm.OrderStatus s
    WHERE NOT EXISTS (SELECT 1 FROM dwh.DimOrderStatus d WHERE d.StatusID = s.StatusID);

    ---------------------------------------------------------------
    -- DimPaymentMethod
    ---------------------------------------------------------------
    UPDATE d
    SET PaymentMethodName = s.PaymentMethodName, PaymentType = s.PaymentType,
        ETL_BatchID = @BatchID, ETL_UpdateDate = SYSDATETIME()
    FROM dwh.DimPaymentMethod d
    JOIN tfm.PaymentMethod s ON s.PaymentMethodID = d.PaymentMethodID
    WHERE d.PaymentMethodKey <> -1
      AND (d.PaymentMethodName <> s.PaymentMethodName OR d.PaymentType <> s.PaymentType);

    INSERT INTO dwh.DimPaymentMethod (PaymentMethodID, PaymentMethodName, PaymentType, ETL_BatchID)
    SELECT s.PaymentMethodID, s.PaymentMethodName, s.PaymentType, @BatchID
    FROM tfm.PaymentMethod s
    WHERE NOT EXISTS (SELECT 1 FROM dwh.DimPaymentMethod d WHERE d.PaymentMethodID = s.PaymentMethodID);

    ---------------------------------------------------------------
    -- DimShippingCity
    ---------------------------------------------------------------
    UPDATE d
    SET CityName = s.CityName, CountryName = s.CountryName, IsDomestic = s.IsDomestic,
        ETL_BatchID = @BatchID, ETL_UpdateDate = SYSDATETIME()
    FROM dwh.DimShippingCity d
    JOIN tfm.ShippingCity s ON s.CityID = d.CityID
    WHERE d.ShippingCityKey <> -1
      AND (d.CityName <> s.CityName OR d.CountryName <> s.CountryName OR d.IsDomestic <> s.IsDomestic);

    INSERT INTO dwh.DimShippingCity (CityID, CityName, CountryName, IsDomestic, ETL_BatchID)
    SELECT s.CityID, s.CityName, s.CountryName, s.IsDomestic, @BatchID
    FROM tfm.ShippingCity s
    WHERE NOT EXISTS (SELECT 1 FROM dwh.DimShippingCity d WHERE d.CityID = s.CityID);
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Load_FactSales
    @BatchID INT
AS
BEGIN
    SET NOCOUNT ON;

    -- 1) Insert NEW order items only (OrderItemID is unique -> the grain is protected)
    --    Each business key is replaced by the dimension's surrogate key (lookup).
    INSERT INTO dwh.FactSales (OrderItemID, OrderID, DateKey, CustomerKey, ProductKey, OrderStatusKey,
                               PaymentMethodKey, ShippingCityKey, Quantity, UnitPriceAtSale, LineTotal, ETL_BatchID)
    SELECT l.OrderItemID,
           l.OrderID,
           dd.DateKey,
           ISNULL(c.CustomerKey, -1),
           ISNULL(p.ProductKey, -1),
           ISNULL(s.OrderStatusKey, -1),
           ISNULL(pm.PaymentMethodKey, -1),
           ISNULL(sc.ShippingCityKey, -1),
           l.Quantity,
           l.UnitPriceAtSale,
           l.LineTotal,
           @BatchID
    FROM tfm.OrderLine l
    JOIN dwh.DimDate dd             ON dd.DateKey = l.DateKey
    LEFT JOIN dwh.DimCustomer c      ON c.CustomerID = l.CustomerID
    LEFT JOIN dwh.DimProduct p       ON p.ProductID = l.ProductID
    LEFT JOIN dwh.DimOrderStatus s   ON s.StatusID = l.StatusID
    LEFT JOIN dwh.DimPaymentMethod pm ON pm.PaymentMethodID = l.PaymentMethodID
    LEFT JOIN dwh.DimShippingCity sc ON sc.CityID = l.ShippingCityID
    WHERE l.IsValid = 1
      AND NOT EXISTS (SELECT 1 FROM dwh.FactSales f WHERE f.OrderItemID = l.OrderItemID);

    -- 2) Refresh order-level attributes that can change after the order is created
    --    (e.g. an order moves from Pending to Completed). Keeps re-runs correct.
    UPDATE f
    SET OrderStatusKey   = ISNULL(s.OrderStatusKey, -1),
        PaymentMethodKey = ISNULL(pm.PaymentMethodKey, -1),
        ShippingCityKey  = ISNULL(sc.ShippingCityKey, -1)
    FROM dwh.FactSales f
    JOIN tfm.OrderLine l             ON l.OrderItemID = f.OrderItemID AND l.IsValid = 1
    LEFT JOIN dwh.DimOrderStatus s    ON s.StatusID = l.StatusID
    LEFT JOIN dwh.DimPaymentMethod pm ON pm.PaymentMethodID = l.PaymentMethodID
    LEFT JOIN dwh.DimShippingCity sc  ON sc.CityID = l.ShippingCityID
    WHERE f.OrderStatusKey   <> ISNULL(s.OrderStatusKey, -1)
       OR f.PaymentMethodKey <> ISNULL(pm.PaymentMethodKey, -1)
       OR f.ShippingCityKey  <> ISNULL(sc.ShippingCityKey, -1);
END;
GO
