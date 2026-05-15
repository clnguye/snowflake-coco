-- =============================================================================
-- 04_audit_tables.sql
-- Creates the 3 pipeline observability tables in SALES_DW.AUDIT
-- These tables are populated automatically by the stored procedures
-- =============================================================================

USE SCHEMA SALES_DW.AUDIT;

-- ── PROC_EXECUTION_LOG ────────────────────────────────────────────────────────
-- One row per stored procedure run. Tracks status, timing, and row counts.
CREATE OR REPLACE TABLE SALES_DW.AUDIT.PROC_EXECUTION_LOG (
    EXECUTION_ID      NUMBER AUTOINCREMENT PRIMARY KEY,
    PROC_NAME         VARCHAR(200)    NOT NULL,
    STATUS            VARCHAR(20)     NOT NULL DEFAULT 'RUNNING',  -- RUNNING | SUCCESS | FAILED
    START_TIME        TIMESTAMP_NTZ   NOT NULL,
    END_TIME          TIMESTAMP_NTZ,
    RUNTIME_SECONDS   FLOAT,
    ROWS_PROCESSED    NUMBER          DEFAULT 0,
    ERROR_MESSAGE     VARCHAR(4000),
    CREATED_AT        TIMESTAMP_NTZ   DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Tracks every stored procedure execution - one row per run';

-- ── ERROR_LOG ─────────────────────────────────────────────────────────────────
-- Captures runtime exceptions thrown during stored procedure execution.
CREATE OR REPLACE TABLE SALES_DW.AUDIT.ERROR_LOG (
    ERROR_ID      NUMBER AUTOINCREMENT PRIMARY KEY,
    EXECUTION_ID  NUMBER           NOT NULL,
    PROC_NAME     VARCHAR(200)     NOT NULL,
    ERROR_STEP    VARCHAR(200),
    SQLCODE       VARCHAR(50),
    SQLERRM       VARCHAR(4000),
    CREATED_AT    TIMESTAMP_NTZ    DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Captures runtime exceptions thrown during stored procedure execution';

-- ── DQ_ISSUE_LOG ──────────────────────────────────────────────────────────────
-- Captures every data quality violation found during pipeline execution.
CREATE OR REPLACE TABLE SALES_DW.AUDIT.DQ_ISSUE_LOG (
    DQ_ID         NUMBER AUTOINCREMENT PRIMARY KEY,
    EXECUTION_ID  NUMBER           NOT NULL,
    PROC_NAME     VARCHAR(200)     NOT NULL,
    SOURCE_TABLE  VARCHAR(200)     NOT NULL,
    CHECK_TYPE    VARCHAR(50)      NOT NULL,  -- NULL_CHECK | DUPLICATE_KEY | NEGATIVE_VALUE | INVALID_FORMAT | REF_INTEGRITY | RANGE_CHECK
    COLUMN_NAME   VARCHAR(200),
    ISSUE_COUNT   NUMBER           NOT NULL DEFAULT 0,
    ISSUE_DETAIL  VARCHAR(2000),
    SEVERITY      VARCHAR(20)      NOT NULL DEFAULT 'WARNING',  -- WARNING | CRITICAL
    CREATED_AT    TIMESTAMP_NTZ    DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Captures every data quality violation found during pipeline execution';
