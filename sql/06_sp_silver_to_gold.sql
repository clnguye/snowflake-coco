-- =============================================================================
-- 06_sp_silver_to_gold.sql
-- Stored procedure: SILVER -> GOLD
-- - Runs 7 DQ checks against SILVER tables + 1 post-load revenue sanity check
-- - Builds all 4 GOLD KPI mart tables
-- - Logs execution stats, DQ issues, and errors to AUDIT schema
-- =============================================================================

USE SCHEMA SALES_DW.SILVER;

CREATE OR REPLACE PROCEDURE SALES_DW.SILVER.SP_SILVER_TO_GOLD()
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
DECLARE
    v_execution_id    NUMBER;
    v_start_time      TIMESTAMP_NTZ;
    v_end_time        TIMESTAMP_NTZ;
    v_runtime         FLOAT;
    v_rows_total      NUMBER DEFAULT 0;
    v_issue_count     NUMBER DEFAULT 0;
    v_silver_total    FLOAT  DEFAULT 0;
    v_gold_total      FLOAT  DEFAULT 0;
    v_proc_name       VARCHAR DEFAULT 'SP_SILVER_TO_GOLD';
    v_step            VARCHAR DEFAULT 'INIT';

BEGIN
    v_start_time := CURRENT_TIMESTAMP();

    -- 1. LOG EXECUTION START
    INSERT INTO SALES_DW.AUDIT.PROC_EXECUTION_LOG (PROC_NAME, STATUS, START_TIME)
    VALUES (:v_proc_name, 'RUNNING', :v_start_time);

    SELECT MAX(EXECUTION_ID) INTO :v_execution_id
    FROM SALES_DW.AUDIT.PROC_EXECUTION_LOG WHERE PROC_NAME = :v_proc_name;

    -- -------------------------------------------------------------------------
    -- 2. DQ CHECKS: SILVER.SALES_FACT
    -- -------------------------------------------------------------------------
    v_step := 'DQ_SILVER_SALES_FACT';

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.SILVER.SALES_FACT
    WHERE CHANNEL IS NULL OR ORDER_STATUS IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'SILVER.SALES_FACT','NULL_CHECK',
                'CHANNEL/ORDER_STATUS',:v_issue_count,'Rows with NULL CHANNEL or ORDER_STATUS','WARNING');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.SILVER.SALES_FACT
    WHERE DATE_KEY IS NULL OR CUSTOMER_KEY IS NULL OR PRODUCT_KEY IS NULL OR LOCATION_KEY IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'SILVER.SALES_FACT','NULL_CHECK',
                'DATE_KEY/CUSTOMER_KEY/PRODUCT_KEY/LOCATION_KEY',
                :v_issue_count,'Rows with NULL foreign key columns','CRITICAL');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.SILVER.SALES_FACT WHERE NET_AMOUNT < 0;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'SILVER.SALES_FACT','NEGATIVE_VALUE',
                'NET_AMOUNT',:v_issue_count,'Rows with negative NET_AMOUNT in SILVER','WARNING');
    END IF;

    -- -------------------------------------------------------------------------
    -- 3. DQ CHECKS: SILVER.CUSTOMER_DIM
    -- -------------------------------------------------------------------------
    v_step := 'DQ_SILVER_CUSTOMER_DIM';

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.SILVER.CUSTOMER_DIM
    WHERE SEGMENT IS NULL OR LOYALTY_TIER IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'SILVER.CUSTOMER_DIM','NULL_CHECK',
                'SEGMENT/LOYALTY_TIER',:v_issue_count,'Rows with NULL SEGMENT or LOYALTY_TIER','WARNING');
    END IF;

    -- -------------------------------------------------------------------------
    -- 4. DQ CHECKS: SILVER.PRODUCT_DIM
    -- -------------------------------------------------------------------------
    v_step := 'DQ_SILVER_PRODUCT_DIM';

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.SILVER.PRODUCT_DIM
    WHERE CATEGORY IS NULL OR BRAND IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'SILVER.PRODUCT_DIM','NULL_CHECK',
                'CATEGORY/BRAND',:v_issue_count,'Rows with NULL CATEGORY or BRAND','WARNING');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.SILVER.PRODUCT_DIM WHERE MARGIN_PCT_NUM IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'SILVER.PRODUCT_DIM','NULL_CHECK',
                'MARGIN_PCT_NUM',:v_issue_count,'MARGIN_PCT_NUM is NULL - cast from BRONZE may have failed','WARNING');
    END IF;

    -- -------------------------------------------------------------------------
    -- 5. DQ CHECKS: SILVER.LOCATION_DIM
    -- -------------------------------------------------------------------------
    v_step := 'DQ_SILVER_LOCATION_DIM';

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.SILVER.LOCATION_DIM
    WHERE REGION IS NULL OR STORE_TYPE IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'SILVER.LOCATION_DIM','NULL_CHECK',
                'REGION/STORE_TYPE',:v_issue_count,'Rows with NULL REGION or STORE_TYPE','WARNING');
    END IF;

    -- -------------------------------------------------------------------------
    -- 6. BUILD GOLD MARTS
    -- -------------------------------------------------------------------------
    v_step := 'BUILD_SALES_BY_CHANNEL';
    CREATE OR REPLACE TABLE SALES_DW.GOLD.SALES_BY_CHANNEL AS
    SELECT t.YEAR, t.QUARTER, t.MONTH_NUM, t.MONTH_NAME, sf.CHANNEL,
           COUNT(DISTINCT sf.SALES_ID)         AS TOTAL_ORDERS,
           SUM(sf.QUANTITY)                    AS TOTAL_QUANTITY,
           ROUND(SUM(sf.GROSS_AMOUNT), 2)      AS TOTAL_GROSS_AMOUNT,
           ROUND(SUM(sf.DISCOUNT_AMOUNT), 2)   AS TOTAL_DISCOUNT_AMOUNT,
           ROUND(SUM(sf.NET_AMOUNT), 2)        AS TOTAL_NET_REVENUE,
           ROUND(SUM(sf.COST_AMOUNT), 2)       AS TOTAL_COST,
           ROUND(SUM(sf.GROSS_PROFIT), 2)      AS TOTAL_GROSS_PROFIT,
           ROUND(AVG(sf.PROFIT_MARGIN_PCT), 2) AS AVG_PROFIT_MARGIN_PCT,
           CURRENT_TIMESTAMP()                 AS _LOADED_AT,
           'SILVER.SALES_FACT+TIME_DIM'        AS _SOURCE
    FROM SALES_DW.SILVER.SALES_FACT sf
    JOIN SALES_DW.SILVER.TIME_DIM t ON sf.DATE_KEY = t.DATE_KEY
    GROUP BY t.YEAR, t.QUARTER, t.MONTH_NUM, t.MONTH_NAME, sf.CHANNEL
    ORDER BY t.YEAR, t.MONTH_NUM, sf.CHANNEL;

    v_step := 'BUILD_SALES_BY_PRODUCT';
    CREATE OR REPLACE TABLE SALES_DW.GOLD.SALES_BY_PRODUCT AS
    SELECT p.CATEGORY, p.SUB_CATEGORY, p.BRAND,
           COUNT(DISTINCT sf.SALES_ID)         AS TOTAL_ORDERS,
           SUM(sf.QUANTITY)                    AS TOTAL_QUANTITY,
           ROUND(SUM(sf.GROSS_AMOUNT), 2)      AS TOTAL_GROSS_AMOUNT,
           ROUND(SUM(sf.DISCOUNT_AMOUNT), 2)   AS TOTAL_DISCOUNT_AMOUNT,
           ROUND(SUM(sf.NET_AMOUNT), 2)        AS TOTAL_NET_REVENUE,
           ROUND(SUM(sf.COST_AMOUNT), 2)       AS TOTAL_COST,
           ROUND(SUM(sf.GROSS_PROFIT), 2)      AS TOTAL_GROSS_PROFIT,
           ROUND(AVG(sf.PROFIT_MARGIN_PCT), 2) AS AVG_PROFIT_MARGIN_PCT,
           CURRENT_TIMESTAMP()                 AS _LOADED_AT,
           'SILVER.SALES_FACT+PRODUCT_DIM'     AS _SOURCE
    FROM SALES_DW.SILVER.SALES_FACT sf
    JOIN SALES_DW.SILVER.PRODUCT_DIM p ON sf.PRODUCT_KEY = p.PRODUCT_KEY
    GROUP BY p.CATEGORY, p.SUB_CATEGORY, p.BRAND
    ORDER BY TOTAL_GROSS_PROFIT DESC;

    v_step := 'BUILD_SALES_BY_REGION';
    CREATE OR REPLACE TABLE SALES_DW.GOLD.SALES_BY_REGION AS
    SELECT l.REGION, l.STORE_TYPE,
           COUNT(DISTINCT sf.SALES_ID)         AS TOTAL_ORDERS,
           SUM(sf.QUANTITY)                    AS TOTAL_QUANTITY,
           ROUND(SUM(sf.GROSS_AMOUNT), 2)      AS TOTAL_GROSS_AMOUNT,
           ROUND(SUM(sf.DISCOUNT_AMOUNT), 2)   AS TOTAL_DISCOUNT_AMOUNT,
           ROUND(SUM(sf.NET_AMOUNT), 2)        AS TOTAL_NET_REVENUE,
           ROUND(SUM(sf.COST_AMOUNT), 2)       AS TOTAL_COST,
           ROUND(SUM(sf.GROSS_PROFIT), 2)      AS TOTAL_GROSS_PROFIT,
           ROUND(AVG(sf.PROFIT_MARGIN_PCT), 2) AS AVG_PROFIT_MARGIN_PCT,
           CURRENT_TIMESTAMP()                 AS _LOADED_AT,
           'SILVER.SALES_FACT+LOCATION_DIM'    AS _SOURCE
    FROM SALES_DW.SILVER.SALES_FACT sf
    JOIN SALES_DW.SILVER.LOCATION_DIM l ON sf.LOCATION_KEY = l.LOCATION_KEY
    GROUP BY l.REGION, l.STORE_TYPE
    ORDER BY TOTAL_NET_REVENUE DESC;

    v_step := 'BUILD_SALES_BY_CUSTOMER_SEGMENT';
    CREATE OR REPLACE TABLE SALES_DW.GOLD.SALES_BY_CUSTOMER_SEGMENT AS
    SELECT c.SEGMENT, c.LOYALTY_TIER,
           COUNT(DISTINCT sf.SALES_ID)         AS TOTAL_ORDERS,
           SUM(sf.QUANTITY)                    AS TOTAL_QUANTITY,
           ROUND(SUM(sf.GROSS_AMOUNT), 2)      AS TOTAL_GROSS_AMOUNT,
           ROUND(SUM(sf.DISCOUNT_AMOUNT), 2)   AS TOTAL_DISCOUNT_AMOUNT,
           ROUND(SUM(sf.NET_AMOUNT), 2)        AS TOTAL_NET_REVENUE,
           ROUND(SUM(sf.COST_AMOUNT), 2)       AS TOTAL_COST,
           ROUND(SUM(sf.GROSS_PROFIT), 2)      AS TOTAL_GROSS_PROFIT,
           ROUND(AVG(sf.PROFIT_MARGIN_PCT), 2) AS AVG_PROFIT_MARGIN_PCT,
           CURRENT_TIMESTAMP()                 AS _LOADED_AT,
           'SILVER.SALES_FACT+CUSTOMER_DIM'    AS _SOURCE
    FROM SALES_DW.SILVER.SALES_FACT sf
    JOIN SALES_DW.SILVER.CUSTOMER_DIM c ON sf.CUSTOMER_KEY = c.CUSTOMER_KEY
    GROUP BY c.SEGMENT, c.LOYALTY_TIER
    ORDER BY TOTAL_NET_REVENUE DESC;

    -- -------------------------------------------------------------------------
    -- 7. POST-LOAD REVENUE SANITY CHECK
    -- -------------------------------------------------------------------------
    v_step := 'SANITY_CHECK_REVENUE';

    SELECT ROUND(SUM(NET_AMOUNT), 2) INTO :v_silver_total FROM SALES_DW.SILVER.SALES_FACT;
    SELECT ROUND(SUM(TOTAL_NET_REVENUE), 2) INTO :v_gold_total FROM SALES_DW.GOLD.SALES_BY_CHANNEL;

    IF (v_silver_total <> v_gold_total) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'GOLD.SALES_BY_CHANNEL','RANGE_CHECK',
                'TOTAL_NET_REVENUE', 1,
                'Revenue mismatch: SILVER=' || :v_silver_total || ' GOLD=' || :v_gold_total,
                'CRITICAL');
    END IF;

    -- -------------------------------------------------------------------------
    -- 8. ROW COUNT
    -- -------------------------------------------------------------------------
    v_step := 'ROW_COUNT';
    SELECT SUM(cnt) INTO :v_rows_total
    FROM (
        SELECT COUNT(*) AS cnt FROM SALES_DW.GOLD.SALES_BY_CHANNEL          UNION ALL
        SELECT COUNT(*)         FROM SALES_DW.GOLD.SALES_BY_PRODUCT          UNION ALL
        SELECT COUNT(*)         FROM SALES_DW.GOLD.SALES_BY_REGION           UNION ALL
        SELECT COUNT(*)         FROM SALES_DW.GOLD.SALES_BY_CUSTOMER_SEGMENT
    );

    -- -------------------------------------------------------------------------
    -- 9. UPDATE EXECUTION LOG: SUCCESS
    -- -------------------------------------------------------------------------
    v_end_time := CURRENT_TIMESTAMP();
    v_runtime  := DATEDIFF('millisecond', :v_start_time, :v_end_time) / 1000.0;

    UPDATE SALES_DW.AUDIT.PROC_EXECUTION_LOG
    SET STATUS = 'SUCCESS', END_TIME = :v_end_time,
        RUNTIME_SECONDS = :v_runtime, ROWS_PROCESSED = :v_rows_total
    WHERE EXECUTION_ID = :v_execution_id;

    RETURN 'SUCCESS: ' || :v_rows_total || ' rows processed in ' || :v_runtime || 's. Execution ID: ' || :v_execution_id;

EXCEPTION
    WHEN OTHER THEN
        INSERT INTO SALES_DW.AUDIT.ERROR_LOG (EXECUTION_ID, PROC_NAME, ERROR_STEP, SQLCODE, SQLERRM)
        VALUES (:v_execution_id, :v_proc_name, :v_step, SQLCODE, SQLERRM);

        v_end_time := CURRENT_TIMESTAMP();
        v_runtime  := DATEDIFF('millisecond', :v_start_time, :v_end_time) / 1000.0;

        UPDATE SALES_DW.AUDIT.PROC_EXECUTION_LOG
        SET STATUS = 'FAILED', END_TIME = :v_end_time,
            RUNTIME_SECONDS = :v_runtime, ERROR_MESSAGE = SQLERRM
        WHERE EXECUTION_ID = :v_execution_id;

        RAISE;
END;
$$;
