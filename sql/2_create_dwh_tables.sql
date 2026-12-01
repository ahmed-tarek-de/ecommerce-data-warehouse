
USE EcommerceDW;
GO
IF OBJECT_ID(N'dwh.FactSales', N'U')        IS NOT NULL DROP TABLE dwh.FactSales;
IF OBJECT_ID(N'dwh.DimDate', N'U')          IS NOT NULL DROP TABLE dwh.DimDate;
IF OBJECT_ID(N'dwh.DimCustomer', N'U')      IS NOT NULL DROP TABLE dwh.DimCustomer;
IF OBJECT_ID(N'dwh.DimProduct', N'U')       IS NOT NULL DROP TABLE dwh.DimProduct;
IF OBJECT_ID(N'dwh.DimOrderStatus', N'U')   IS NOT NULL DROP TABLE dwh.DimOrderStatus;
IF OBJECT_ID(N'dwh.DimPaymentMethod', N'U') IS NOT NULL DROP TABLE dwh.DimPaymentMethod;
IF OBJECT_ID(N'dwh.DimShippingCity', N'U')  IS NOT NULL DROP TABLE dwh.DimShippingCity;
GO


CREATE TABLE dwh.DimDate (
    DateKey         INT          NOT NULL CONSTRAINT PK_DimDate PRIMARY KEY,   -- yyyymmdd
    FullDate        DATE         NOT NULL CONSTRAINT UQ_DimDate_FullDate UNIQUE,
    DayOfMonth      TINYINT      NOT NULL,
    DayName         NVARCHAR(10) NOT NULL,
    DayOfWeekNumber TINYINT      NOT NULL,   -- 1 = Monday ... 7 = Sunday
    IsWeekend       BIT          NOT NULL,
    MonthNumber     TINYINT      NOT NULL,
    MonthName       NVARCHAR(10) NOT NULL,
    YearMonth       CHAR(7)      NOT NULL,   -- e.g. 2025-03
    QuarterNumber   TINYINT      NOT NULL,
    QuarterName     CHAR(2)      NOT NULL,
    YearNumber      SMALLINT     NOT NULL
);
GO

-- ---------- DimCustomer (customer + HOME city/country, denormalized) ----------
CREATE TABLE dwh.DimCustomer (
    CustomerKey      INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimCustomer PRIMARY KEY,
    CustomerID       INT           NOT NULL CONSTRAINT UQ_DimCustomer_CustomerID UNIQUE,  -- business key
    CustomerName     NVARCHAR(150) NOT NULL,
    Email            NVARCHAR(200) NOT NULL,
    Phone            NVARCHAR(30)  NOT NULL,
    RegistrationDate DATE          NULL,
    HomeCityName     NVARCHAR(100) NOT NULL,
    HomeCountryName  NVARCHAR(100) NOT NULL,
    ETL_BatchID      INT           NOT NULL,
    ETL_LoadDate     DATETIME2(0)  NOT NULL CONSTRAINT DF_DimCustomer_Load DEFAULT SYSDATETIME(),
    ETL_UpdateDate   DATETIME2(0)  NULL
);
GO

-- ---------- DimProduct (product + category, denormalized) ----------
CREATE TABLE dwh.DimProduct (
    ProductKey       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimProduct PRIMARY KEY,
    ProductID        INT           NOT NULL CONSTRAINT UQ_DimProduct_ProductID UNIQUE,
    ProductName      NVARCHAR(150) NOT NULL,
    CategoryID       INT           NULL,
    CategoryName     NVARCHAR(100) NOT NULL,
    CurrentUnitPrice DECIMAL(12,2) NOT NULL,   -- CURRENT list price (not the price at sale)
    PriceBand        NVARCHAR(10)  NOT NULL,   -- Low < 500, Medium < 2000, High >= 2000
    IsActive         BIT           NOT NULL,
    ProductStatus    NVARCHAR(10)  NOT NULL,
    ETL_BatchID      INT           NOT NULL,
    ETL_LoadDate     DATETIME2(0)  NOT NULL CONSTRAINT DF_DimProduct_Load DEFAULT SYSDATETIME(),
    ETL_UpdateDate   DATETIME2(0)  NULL
);
GO

-- ---------- DimOrderStatus ----------
CREATE TABLE dwh.DimOrderStatus (
    OrderStatusKey INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimOrderStatus PRIMARY KEY,
    StatusID       INT           NOT NULL CONSTRAINT UQ_DimOrderStatus_StatusID UNIQUE,
    StatusName     NVARCHAR(50)  NOT NULL,
    IsCompleted    BIT           NOT NULL,
    IsCancelled    BIT           NOT NULL,
    ETL_BatchID    INT           NOT NULL,
    ETL_LoadDate   DATETIME2(0)  NOT NULL CONSTRAINT DF_DimOrderStatus_Load DEFAULT SYSDATETIME(),
    ETL_UpdateDate DATETIME2(0)  NULL
);
GO

-- ---------- DimPaymentMethod ----------
CREATE TABLE dwh.DimPaymentMethod (
    PaymentMethodKey  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimPaymentMethod PRIMARY KEY,
    PaymentMethodID   INT           NOT NULL CONSTRAINT UQ_DimPaymentMethod_ID UNIQUE,
    PaymentMethodName NVARCHAR(80)  NOT NULL,
    PaymentType       NVARCHAR(10)  NOT NULL,   -- Cash / Card / Digital
    ETL_BatchID       INT           NOT NULL,
    ETL_LoadDate      DATETIME2(0)  NOT NULL CONSTRAINT DF_DimPaymentMethod_Load DEFAULT SYSDATETIME(),
    ETL_UpdateDate    DATETIME2(0)  NULL
);
GO

-- ---------- DimShippingCity (ROLE: where the order is shipped, NOT the customer's home city) ----------
CREATE TABLE dwh.DimShippingCity (
    ShippingCityKey INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimShippingCity PRIMARY KEY,
    CityID          INT           NOT NULL CONSTRAINT UQ_DimShippingCity_CityID UNIQUE,
    CityName        NVARCHAR(100) NOT NULL,
    CountryName     NVARCHAR(100) NOT NULL,
    IsDomestic      BIT           NOT NULL,   -- 1 = Egypt, 0 = international
    ETL_BatchID     INT           NOT NULL,
    ETL_LoadDate    DATETIME2(0)  NOT NULL CONSTRAINT DF_DimShippingCity_Load DEFAULT SYSDATETIME(),
    ETL_UpdateDate  DATETIME2(0)  NULL
);
GO

-- ---------- FactSales (grain = one order item) ----------
CREATE TABLE dwh.FactSales (
    SalesKey         BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_FactSales PRIMARY KEY,
    OrderItemID      INT           NOT NULL CONSTRAINT UQ_FactSales_OrderItemID UNIQUE,  -- enforces the grain
    OrderID          INT           NOT NULL,   -- degenerate dimension (needed for distinct order counts)
    DateKey          INT           NOT NULL,
    CustomerKey      INT           NOT NULL,
    ProductKey       INT           NOT NULL,
    OrderStatusKey   INT           NOT NULL,
    PaymentMethodKey INT           NOT NULL,
    ShippingCityKey  INT           NOT NULL,
    Quantity         INT           NOT NULL,
    UnitPriceAtSale  DECIMAL(12,2) NOT NULL,   -- historical selling price
    LineTotal        DECIMAL(12,2) NOT NULL,
    ETL_BatchID      INT           NOT NULL,
    ETL_LoadDate     DATETIME2(0)  NOT NULL CONSTRAINT DF_FactSales_Load DEFAULT SYSDATETIME(),
    CONSTRAINT CK_FactSales_Quantity CHECK (Quantity > 0),
    CONSTRAINT CK_FactSales_Amounts  CHECK (UnitPriceAtSale >= 0 AND LineTotal >= 0),
    CONSTRAINT FK_FactSales_DimDate          FOREIGN KEY (DateKey)          REFERENCES dwh.DimDate(DateKey),
    CONSTRAINT FK_FactSales_DimCustomer      FOREIGN KEY (CustomerKey)      REFERENCES dwh.DimCustomer(CustomerKey),
    CONSTRAINT FK_FactSales_DimProduct       FOREIGN KEY (ProductKey)       REFERENCES dwh.DimProduct(ProductKey),
    CONSTRAINT FK_FactSales_DimOrderStatus   FOREIGN KEY (OrderStatusKey)   REFERENCES dwh.DimOrderStatus(OrderStatusKey),
    CONSTRAINT FK_FactSales_DimPaymentMethod FOREIGN KEY (PaymentMethodKey) REFERENCES dwh.DimPaymentMethod(PaymentMethodKey),
    CONSTRAINT FK_FactSales_DimShippingCity  FOREIGN KEY (ShippingCityKey)  REFERENCES dwh.DimShippingCity(ShippingCityKey)
);
GO
-- Indexes on the foreign keys (speed up joins from the dimensions)
CREATE INDEX IX_FactSales_OrderID         ON dwh.FactSales (OrderID);
CREATE INDEX IX_FactSales_DateKey         ON dwh.FactSales (DateKey);
CREATE INDEX IX_FactSales_CustomerKey     ON dwh.FactSales (CustomerKey);
CREATE INDEX IX_FactSales_ProductKey      ON dwh.FactSales (ProductKey);
CREATE INDEX IX_FactSales_OrderStatusKey  ON dwh.FactSales (OrderStatusKey);
CREATE INDEX IX_FactSales_PaymentMethodKey ON dwh.FactSales (PaymentMethodKey);
CREATE INDEX IX_FactSales_ShippingCityKey ON dwh.FactSales (ShippingCityKey);
GO

-- ---------- "Unknown" members (key = -1) so a fact row never points to nothing ----------
SET IDENTITY_INSERT dwh.DimCustomer ON;
INSERT INTO dwh.DimCustomer (CustomerKey, CustomerID, CustomerName, Email, Phone, RegistrationDate, HomeCityName, HomeCountryName, ETL_BatchID)
VALUES (-1, -1, N'Unknown', N'N/A', N'N/A', NULL, N'Unknown', N'Unknown', 0);
SET IDENTITY_INSERT dwh.DimCustomer OFF;

SET IDENTITY_INSERT dwh.DimProduct ON;
INSERT INTO dwh.DimProduct (ProductKey, ProductID, ProductName, CategoryID, CategoryName, CurrentUnitPrice, PriceBand, IsActive, ProductStatus, ETL_BatchID)
VALUES (-1, -1, N'Unknown', NULL, N'Unknown', 0, N'Low', 0, N'Inactive', 0);
SET IDENTITY_INSERT dwh.DimProduct OFF;

SET IDENTITY_INSERT dwh.DimOrderStatus ON;
INSERT INTO dwh.DimOrderStatus (OrderStatusKey, StatusID, StatusName, IsCompleted, IsCancelled, ETL_BatchID)
VALUES (-1, -1, N'Unknown', 0, 0, 0);
SET IDENTITY_INSERT dwh.DimOrderStatus OFF;

SET IDENTITY_INSERT dwh.DimPaymentMethod ON;
INSERT INTO dwh.DimPaymentMethod (PaymentMethodKey, PaymentMethodID, PaymentMethodName, PaymentType, ETL_BatchID)
VALUES (-1, -1, N'Unknown', N'Unknown', 0);
SET IDENTITY_INSERT dwh.DimPaymentMethod OFF;

SET IDENTITY_INSERT dwh.DimShippingCity ON;
INSERT INTO dwh.DimShippingCity (ShippingCityKey, CityID, CityName, CountryName, IsDomestic, ETL_BatchID)
VALUES (-1, -1, N'Unknown', N'Unknown', 0, 0);
SET IDENTITY_INSERT dwh.DimShippingCity OFF;
GO

SELECT s.name + N'.' + t.name AS TableName FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE s.name = N'dwh' ORDER BY t.name;
GO
