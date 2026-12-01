USE master;
GO
IF DB_ID(N'EcommerceDW') IS NULL
    CREATE DATABASE EcommerceDW;
GO
USE EcommerceDW;
GO
IF SCHEMA_ID(N'stg') IS NULL EXEC (N'CREATE SCHEMA stg');
IF SCHEMA_ID(N'tfm') IS NULL EXEC (N'CREATE SCHEMA tfm');
IF SCHEMA_ID(N'dwh') IS NULL EXEC (N'CREATE SCHEMA dwh');
IF SCHEMA_ID(N'etl') IS NULL EXEC (N'CREATE SCHEMA etl');
GO
SELECT name AS SchemaName FROM sys.schemas WHERE name IN (N'stg', N'tfm', N'dwh', N'etl');
GO
