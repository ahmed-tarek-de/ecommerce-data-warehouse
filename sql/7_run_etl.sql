
USE EcommerceDW;
GO
CREATE OR ALTER PROCEDURE etl.usp_Run_ETL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @BatchID INT;

    INSERT INTO etl.BatchLog (StartTime, Status) VALUES (SYSDATETIME(), 'Running');
    SET @BatchID = SCOPE_IDENTITY();

    BEGIN TRY
        EXEC etl.usp_Extract_To_Staging @BatchID;
        EXEC etl.usp_Transform          @BatchID;
        EXEC etl.usp_Load_Dimensions    @BatchID;
        EXEC etl.usp_Load_FactSales     @BatchID;

        UPDATE etl.BatchLog
        SET EndTime        = SYSDATETIME(),
            Status         = 'Succeeded',
            RowsExtracted  = (SELECT COUNT(*) FROM stg.OrderItems),
            RowsRejected   = (SELECT COUNT(*) FROM etl.DQ_Log WHERE BatchID = @BatchID AND Severity = 'REJECT'),
            RowsLoadedFact = (SELECT COUNT(*) FROM dwh.FactSales WHERE ETL_BatchID = @BatchID)
        WHERE BatchID = @BatchID;
    END TRY
    BEGIN CATCH
        UPDATE etl.BatchLog
        SET EndTime = SYSDATETIME(), Status = 'Failed', ErrorMessage = LEFT(ERROR_MESSAGE(), 4000)
        WHERE BatchID = @BatchID;
        THROW;
    END CATCH
END;
GO

-- ---------- RUN THE ETL ----------
EXEC etl.usp_Run_ETL;
GO

-- ---------- Quick look at the result ----------
SELECT TOP (5) * FROM etl.BatchLog ORDER BY BatchID DESC;

SELECT 'stg.OrderItems' AS TableName, COUNT(*) AS Rows_ FROM stg.OrderItems
UNION ALL SELECT 'tfm.OrderLine (valid)', COUNT(*) FROM tfm.OrderLine WHERE IsValid = 1
UNION ALL SELECT 'dwh.DimDate',          COUNT(*) FROM dwh.DimDate
UNION ALL SELECT 'dwh.DimCustomer',      COUNT(*) FROM dwh.DimCustomer
UNION ALL SELECT 'dwh.DimProduct',       COUNT(*) FROM dwh.DimProduct
UNION ALL SELECT 'dwh.DimOrderStatus',   COUNT(*) FROM dwh.DimOrderStatus
UNION ALL SELECT 'dwh.DimPaymentMethod', COUNT(*) FROM dwh.DimPaymentMethod
UNION ALL SELECT 'dwh.DimShippingCity',  COUNT(*) FROM dwh.DimShippingCity
UNION ALL SELECT 'dwh.FactSales',        COUNT(*) FROM dwh.FactSales;

SELECT Severity, IssueType, COUNT(*) AS Cnt
FROM etl.DQ_Log
WHERE BatchID = (SELECT MAX(BatchID) FROM etl.BatchLog)
GROUP BY Severity, IssueType
ORDER BY Severity, IssueType;
GO
