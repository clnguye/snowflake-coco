-- =============================================================================
-- 01_database_and_schemas.sql
-- Creates the SALES_DW database and all Medallion Architecture schemas
-- =============================================================================

CREATE DATABASE IF NOT EXISTS SALES_DW
    COMMENT = 'Sales Data Warehouse - Medallion Architecture';

-- BRONZE: raw ingestion zone (exact copy of source data)
CREATE SCHEMA IF NOT EXISTS SALES_DW.BRONZE
    COMMENT = 'Raw ingestion zone - data loaded exactly as received from source';

-- SILVER: cleansed and conformed data
CREATE SCHEMA IF NOT EXISTS SALES_DW.SILVER
    COMMENT = 'Cleansed and type-conformed data transformed from BRONZE';

-- GOLD: aggregated, business-ready marts
CREATE SCHEMA IF NOT EXISTS SALES_DW.GOLD
    COMMENT = 'Aggregated KPI marts for reporting and analytics';

-- AUDIT: pipeline observability (execution logs, errors, DQ issues)
CREATE SCHEMA IF NOT EXISTS SALES_DW.AUDIT
    COMMENT = 'Pipeline observability - execution stats, errors, and DQ violations';
