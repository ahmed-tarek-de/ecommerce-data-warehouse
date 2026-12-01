# E-Commerce Data Warehouse

An end-to-end data warehouse built with **SQL Server and T-SQL**. It extracts data from an e-commerce OLTP database, cleans and validates it, and loads it into a **Kimball Star Schema** ready for analytics.

## Problem

An OLTP database is designed for fast transactions, not for reporting. This project turns the operational `EcommerceOLTP` database into an analytical warehouse (`EcommerceDW`) that answers business questions such as monthly sales, top categories, top customers and cancellation rate, with simple queries.

## Architecture

```
EcommerceOLTP  →  stg (Staging)  →  tfm (Transform)  →  dwh (Star Schema)
   (source)         extract            clean & validate        dimensions + fact
                                                   ↘ etl (BatchLog, DQ_Log)
```

| Schema | Purpose |
|---|---|
| `stg` | Raw copy of the 9 source tables, plus ETL metadata columns |
| `tfm` | Cleaned and validated data with calculated fields (e.g. `PriceBand`) |
| `dwh` | Final star schema:
