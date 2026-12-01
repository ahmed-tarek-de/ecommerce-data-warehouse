
USE EcommerceDW;
GO

IF OBJECT_ID(N'stg.Countries', N'U') IS NOT NULL DROP TABLE stg.Countries;
GO
CREATE TABLE stg.Countries (
    CountryID INT NOT NULL,
    CountryName NVARCHAR(100) NOT NULL,
    ETL_BatchID INT NOT NULL,
    ETL_ExtractDate DATETIME2(0) NOT NULL CONSTRAINT DF_stg_Countries_Extract DEFAULT SYSDATETIME(),
    ETL_SourceSystem VARCHAR(50) NOT NULL CONSTRAINT DF_stg_Countries_Src DEFAULT 'EcommerceOLTP'
);
GO
IF OBJECT_ID(N'stg.Cities', N'U') IS NOT NULL DROP TABLE stg.Cities;
GO
CREATE TABLE stg.Cities (
    CityID INT NOT NULL,
    CityName NVARCHAR(100) NOT NULL,
    CountryID INT NOT NULL,
    ETL_BatchID INT NOT NULL,
    ETL_ExtractDate DATETIME2(0) NOT NULL CONSTRAINT DF_stg_Cities_Extract DEFAULT SYSDATETIME(),
    ETL_SourceSystem VARCHAR(50) NOT NULL CONSTRAINT DF_stg_Cities_Src DEFAULT 'EcommerceOLTP'
);
GO
IF OBJECT_ID(N'stg.Customers', N'U') IS NOT NULL DROP TABLE stg.Customers;
GO
CREATE TABLE stg.Customers (
    CustomerID INT NOT NULL,
    CustomerName NVARCHAR(150) NOT NULL,
    Email NVARCHAR(200) NULL,
    Phone NVARCHAR(30) NULL,
    CityID INT NOT NULL,
    RegistrationDate DATE NOT NULL,
    ETL_BatchID INT NOT NULL,
    ETL_ExtractDate DATETIME2(0) NOT NULL CONSTRAINT DF_stg_Customers_Extract DEFAULT SYSDATETIME(),
    ETL_SourceSystem VARCHAR(50) NOT NULL CONSTRAINT DF_stg_Customers_Src DEFAULT 'EcommerceOLTP'
);
GO
IF OBJECT_ID(N'stg.Categories', N'U') IS NOT NULL DROP TABLE stg.Categories;
GO
CREATE TABLE stg.Categories (
    CategoryID INT NOT NULL,
    CategoryName NVARCHAR(100) NOT NULL,
    ETL_BatchID INT NOT NULL,
    ETL_ExtractDate DATETIME2(0) NOT NULL CONSTRAINT DF_stg_Categories_Extract DEFAULT SYSDATETIME(),
    ETL_SourceSystem VARCHAR(50) NOT NULL CONSTRAINT DF_stg_Categories_Src DEFAULT 'EcommerceOLTP'
);
GO
IF OBJECT_ID(N'stg.Products', N'U') IS NOT NULL DROP TABLE stg.Products;
GO
CREATE TABLE stg.Products (
    ProductID INT NOT NULL,
    ProductName NVARCHAR(150) NOT NULL,
    CategoryID INT NOT NULL,
    CurrentUnitPrice DECIMAL(12,2) NOT NULL,
    IsActive BIT NOT NULL,
    ETL_BatchID INT NOT NULL,
    ETL_ExtractDate DATETIME2(0) NOT NULL CONSTRAINT DF_stg_Products_Extract DEFAULT SYSDATETIME(),
    ETL_SourceSystem VARCHAR(50) NOT NULL CONSTRAINT DF_stg_Products_Src DEFAULT 'EcommerceOLTP'
);
GO
IF OBJECT_ID(N'stg.OrderStatuses', N'U') IS NOT NULL DROP TABLE stg.OrderStatuses;
GO
CREATE TABLE stg.OrderStatuses (
    StatusID INT NOT NULL,
    StatusName NVARCHAR(50) NOT NULL,
    ETL_BatchID INT NOT NULL,
    ETL_ExtractDate DATETIME2(0) NOT NULL CONSTRAINT DF_stg_OrderStatuses_Extract DEFAULT SYSDATETIME(),
    ETL_SourceSystem VARCHAR(50) NOT NULL CONSTRAINT DF_stg_OrderStatuses_Src DEFAULT 'EcommerceOLTP'
);
GO
IF OBJECT_ID(N'stg.PaymentMethods', N'U') IS NOT NULL DROP TABLE stg.PaymentMethods;
GO
CREATE TABLE stg.PaymentMethods (
    PaymentMethodID INT NOT NULL,
    MethodName NVARCHAR(80) NOT NULL,
    ETL_BatchID INT NOT NULL,
    ETL_ExtractDate DATETIME2(0) NOT NULL CONSTRAINT DF_stg_PaymentMethods_Extract DEFAULT SYSDATETIME(),
    ETL_SourceSystem VARCHAR(50) NOT NULL CONSTRAINT DF_stg_PaymentMethods_Src DEFAULT 'EcommerceOLTP'
);
GO
IF OBJECT_ID(N'stg.Orders', N'U') IS NOT NULL DROP TABLE stg.Orders;
GO
CREATE TABLE stg.Orders (
    OrderID INT NOT NULL,
    CustomerID INT NOT NULL,
    OrderDate DATE NOT NULL,
    StatusID INT NOT NULL,
    PaymentMethodID INT NOT NULL,
    ShippingCityID INT NOT NULL,
    ETL_BatchID INT NOT NULL,
    ETL_ExtractDate DATETIME2(0) NOT NULL CONSTRAINT DF_stg_Orders_Extract DEFAULT SYSDATETIME(),
    ETL_SourceSystem VARCHAR(50) NOT NULL CONSTRAINT DF_stg_Orders_Src DEFAULT 'EcommerceOLTP'
);
GO
IF OBJECT_ID(N'stg.OrderItems', N'U') IS NOT NULL DROP TABLE stg.OrderItems;
GO
CREATE TABLE stg.OrderItems (
    OrderItemID INT NOT NULL,
    OrderID INT NOT NULL,
    ProductID INT NOT NULL,
    Quantity INT NOT NULL,
    UnitPriceAtSale DECIMAL(12,2) NOT NULL,
    LineTotal DECIMAL(12,2) NOT NULL,
    ETL_BatchID INT NOT NULL,
    ETL_ExtractDate DATETIME2(0) NOT NULL CONSTRAINT DF_stg_OrderItems_Extract DEFAULT SYSDATETIME(),
    ETL_SourceSystem VARCHAR(50) NOT NULL CONSTRAINT DF_stg_OrderItems_Src DEFAULT 'EcommerceOLTP'
);
GO

-- ---------- ETL audit: one row per ETL run ----------
IF OBJECT_ID(N'etl.BatchLog', N'U') IS NOT NULL DROP TABLE etl.BatchLog;
GO
CREATE TABLE etl.BatchLog (
    BatchID        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_BatchLog PRIMARY KEY,
    StartTime      DATETIME2(0)   NOT NULL CONSTRAINT DF_BatchLog_Start DEFAULT SYSDATETIME(),
    EndTime        DATETIME2(0)   NULL,
    Status         VARCHAR(20)    NOT NULL CONSTRAINT DF_BatchLog_Status DEFAULT 'Running',
    RowsExtracted  INT            NULL,   -- OrderItems rows read into staging
    RowsRejected   INT            NULL,   -- rows excluded from the fact
    RowsLoadedFact INT            NULL,   -- new fact rows inserted in this run
    ErrorMessage   NVARCHAR(4000) NULL
);
GO
-- ---------- ETL audit: data-quality log (rejected rows, fixes, warnings) ----------
IF OBJECT_ID(N'etl.DQ_Log', N'U') IS NOT NULL DROP TABLE etl.DQ_Log;
GO
CREATE TABLE etl.DQ_Log (
    DQID        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DQ_Log PRIMARY KEY,
    BatchID     INT            NOT NULL,
    SourceTable VARCHAR(50)    NOT NULL,
    SourceKey   VARCHAR(100)   NOT NULL,
    IssueType   VARCHAR(60)    NOT NULL,
    Severity    VARCHAR(10)    NOT NULL,   -- REJECT = row excluded, FIXED = value corrected, WARNING = loaded but suspicious
    Details     NVARCHAR(400)  NULL,
    LoggedAt    DATETIME2(0)   NOT NULL CONSTRAINT DF_DQ_Log_At DEFAULT SYSDATETIME(),
    CONSTRAINT CK_DQ_Log_Severity CHECK (Severity IN ('REJECT','FIXED','WARNING'))
);
GO
SELECT s.name + N'.' + t.name AS TableName FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE s.name IN (N'stg', N'etl') ORDER BY s.name, t.name;
GO
