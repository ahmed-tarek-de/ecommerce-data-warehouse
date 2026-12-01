
USE EcommerceDW;
GO
CREATE OR ALTER PROCEDURE etl.usp_Extract_To_Staging
    @BatchID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @now DATETIME2(0) = SYSDATETIME();

    TRUNCATE TABLE stg.Countries;
    INSERT INTO stg.Countries (CountryID, CountryName, ETL_BatchID, ETL_ExtractDate)
    SELECT CountryID, CountryName, @BatchID, @now FROM EcommerceOLTP.dbo.Countries;

    TRUNCATE TABLE stg.Cities;
    INSERT INTO stg.Cities (CityID, CityName, CountryID, ETL_BatchID, ETL_ExtractDate)
    SELECT CityID, CityName, CountryID, @BatchID, @now FROM EcommerceOLTP.dbo.Cities;

    TRUNCATE TABLE stg.Customers;
    INSERT INTO stg.Customers (CustomerID, CustomerName, Email, Phone, CityID, RegistrationDate, ETL_BatchID, ETL_ExtractDate)
    SELECT CustomerID, CustomerName, Email, Phone, CityID, RegistrationDate, @BatchID, @now FROM EcommerceOLTP.dbo.Customers;

    TRUNCATE TABLE stg.Categories;
    INSERT INTO stg.Categories (CategoryID, CategoryName, ETL_BatchID, ETL_ExtractDate)
    SELECT CategoryID, CategoryName, @BatchID, @now FROM EcommerceOLTP.dbo.Categories;

    TRUNCATE TABLE stg.Products;
    INSERT INTO stg.Products (ProductID, ProductName, CategoryID, CurrentUnitPrice, IsActive, ETL_BatchID, ETL_ExtractDate)
    SELECT ProductID, ProductName, CategoryID, CurrentUnitPrice, IsActive, @BatchID, @now FROM EcommerceOLTP.dbo.Products;

    TRUNCATE TABLE stg.OrderStatuses;
    INSERT INTO stg.OrderStatuses (StatusID, StatusName, ETL_BatchID, ETL_ExtractDate)
    SELECT StatusID, StatusName, @BatchID, @now FROM EcommerceOLTP.dbo.OrderStatuses;

    TRUNCATE TABLE stg.PaymentMethods;
    INSERT INTO stg.PaymentMethods (PaymentMethodID, MethodName, ETL_BatchID, ETL_ExtractDate)
    SELECT PaymentMethodID, MethodName, @BatchID, @now FROM EcommerceOLTP.dbo.PaymentMethods;

    TRUNCATE TABLE stg.Orders;
    INSERT INTO stg.Orders (OrderID, CustomerID, OrderDate, StatusID, PaymentMethodID, ShippingCityID, ETL_BatchID, ETL_ExtractDate)
    SELECT OrderID, CustomerID, OrderDate, StatusID, PaymentMethodID, ShippingCityID, @BatchID, @now FROM EcommerceOLTP.dbo.Orders;

    TRUNCATE TABLE stg.OrderItems;
    INSERT INTO stg.OrderItems (OrderItemID, OrderID, ProductID, Quantity, UnitPriceAtSale, LineTotal, ETL_BatchID, ETL_ExtractDate)
    SELECT OrderItemID, OrderID, ProductID, Quantity, UnitPriceAtSale, LineTotal, @BatchID, @now FROM EcommerceOLTP.dbo.OrderItems;

END;
GO
