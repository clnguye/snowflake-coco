-- =============================================================================
-- 05_sp_bronze_to_silver.sql
-- Stored procedure: BRONZE -> SILVER
-- - Runs 20 DQ checks across all 5 BRONZE tables
-- - Transforms and loads all 5 SILVER tables
-- - Logs execution stats, DQ issues, and errors to AUDIT schema
-- =============================================================================

USE SCHEMA SALES_DW.BRONZE;

CREATE OR REPLACE PROCEDURE SALES_DW.BRONZE.SP_BRONZE_TO_SILVER()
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
    v_proc_name       VARCHAR DEFAULT 'SP_BRONZE_TO_SILVER';
    v_step            VARCHAR DEFAULT 'INIT';

BEGIN
    v_start_time := CURRENT_TIMESTAMP();

    -- 1. LOG EXECUTION START
    INSERT INTO SALES_DW.AUDIT.PROC_EXECUTION_LOG (PROC_NAME, STATUS, START_TIME)
    VALUES (:v_proc_name, 'RUNNING', :v_start_time);

    SELECT MAX(EXECUTION_ID) INTO :v_execution_id
    FROM SALES_DW.AUDIT.PROC_EXECUTION_LOG WHERE PROC_NAME = :v_proc_name;

    -- -------------------------------------------------------------------------
    -- 2. DQ CHECKS: SALES_FACT
    -- -------------------------------------------------------------------------
    v_step := 'DQ_SALES_FACT';

    -- NULL key columns
    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.SALES_FACT
    WHERE SALES_ID IS NULL OR DATE_KEY IS NULL OR CUSTOMER_KEY IS NULL
       OR PRODUCT_KEY IS NULL OR LOCATION_KEY IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.SALES_FACT','NULL_CHECK',
                'SALES_ID/DATE_KEY/CUSTOMER_KEY/PRODUCT_KEY/LOCATION_KEY',
                :v_issue_count,'Rows with NULL key columns','CRITICAL');
    END IF;

    -- Duplicate SALES_ID
    SELECT COUNT(*) INTO :v_issue_count
    FROM (SELECT SALES_ID FROM SALES_DW.BRONZE.SALES_FACT GROUP BY SALES_ID HAVING COUNT(*) > 1);
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.SALES_FACT','DUPLICATE_KEY',
                'SALES_ID',:v_issue_count,'Duplicate SALES_ID values found','CRITICAL');
    END IF;

    -- Negative amounts
    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.SALES_FACT
    WHERE NET_AMOUNT < 0 OR GROSS_AMOUNT < 0;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.SALES_FACT','NEGATIVE_VALUE',
                'NET_AMOUNT/GROSS_AMOUNT',:v_issue_count,'Rows with negative amounts','WARNING');
    END IF;

    -- Referential integrity: CUSTOMER_KEY
    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.SALES_FACT sf
    WHERE NOT EXISTS (SELECT 1 FROM SALES_DW.BRONZE.CUSTOMER_DIM c WHERE c.CUSTOMER_KEY = sf.CUSTOMER_KEY);
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.SALES_FACT','REF_INTEGRITY',
                'CUSTOMER_KEY',:v_issue_count,'CUSTOMER_KEY not found in CUSTOMER_DIM','CRITICAL');
    END IF;

    -- Referential integrity: PRODUCT_KEY
    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.SALES_FACT sf
    WHERE NOT EXISTS (SELECT 1 FROM SALES_DW.BRONZE.PRODUCT_DIM p WHERE p.PRODUCT_KEY = sf.PRODUCT_KEY);
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.SALES_FACT','REF_INTEGRITY',
                'PRODUCT_KEY',:v_issue_count,'PRODUCT_KEY not found in PRODUCT_DIM','CRITICAL');
    END IF;

    -- Referential integrity: DATE_KEY
    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.SALES_FACT sf
    WHERE NOT EXISTS (SELECT 1 FROM SALES_DW.BRONZE.TIME_DIM t WHERE t.DATE_KEY = sf.DATE_KEY);
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.SALES_FACT','REF_INTEGRITY',
                'DATE_KEY',:v_issue_count,'DATE_KEY not found in TIME_DIM','CRITICAL');
    END IF;

    -- Referential integrity: LOCATION_KEY
    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.SALES_FACT sf
    WHERE NOT EXISTS (SELECT 1 FROM SALES_DW.BRONZE.LOCATION_DIM l WHERE l.LOCATION_KEY = sf.LOCATION_KEY);
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.SALES_FACT','REF_INTEGRITY',
                'LOCATION_KEY',:v_issue_count,'LOCATION_KEY not found in LOCATION_DIM','CRITICAL');
    END IF;

    -- -------------------------------------------------------------------------
    -- 3. DQ CHECKS: CUSTOMER_DIM
    -- -------------------------------------------------------------------------
    v_step := 'DQ_CUSTOMER_DIM';

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.CUSTOMER_DIM
    WHERE CUSTOMER_KEY IS NULL OR EMAIL IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.CUSTOMER_DIM','NULL_CHECK',
                'CUSTOMER_KEY/EMAIL',:v_issue_count,'Rows with NULL CUSTOMER_KEY or EMAIL','CRITICAL');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count
    FROM (SELECT CUSTOMER_KEY FROM SALES_DW.BRONZE.CUSTOMER_DIM GROUP BY CUSTOMER_KEY HAVING COUNT(*) > 1);
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.CUSTOMER_DIM','DUPLICATE_KEY',
                'CUSTOMER_KEY',:v_issue_count,'Duplicate CUSTOMER_KEY values found','CRITICAL');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.CUSTOMER_DIM
    WHERE TRY_TO_DATE(REPLACE(REGISTRATION_DATE::VARCHAR,'"','')) IS NULL
      AND REGISTRATION_DATE IS NOT NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.CUSTOMER_DIM','INVALID_FORMAT',
                'REGISTRATION_DATE',:v_issue_count,'REGISTRATION_DATE cannot be parsed as date','WARNING');
    END IF;

    -- -------------------------------------------------------------------------
    -- 4. DQ CHECKS: PRODUCT_DIM
    -- -------------------------------------------------------------------------
    v_step := 'DQ_PRODUCT_DIM';

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.PRODUCT_DIM
    WHERE PRODUCT_KEY IS NULL OR PRODUCT_NAME IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.PRODUCT_DIM','NULL_CHECK',
                'PRODUCT_KEY/PRODUCT_NAME',:v_issue_count,'Rows with NULL PRODUCT_KEY or PRODUCT_NAME','CRITICAL');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count
    FROM (SELECT PRODUCT_KEY FROM SALES_DW.BRONZE.PRODUCT_DIM GROUP BY PRODUCT_KEY HAVING COUNT(*) > 1);
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.PRODUCT_DIM','DUPLICATE_KEY',
                'PRODUCT_KEY',:v_issue_count,'Duplicate PRODUCT_KEY values found','CRITICAL');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.PRODUCT_DIM
    WHERE MARGIN_PCT NOT LIKE '%!%%' ESCAPE '!' AND MARGIN_PCT IS NOT NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.PRODUCT_DIM','INVALID_FORMAT',
                'MARGIN_PCT',:v_issue_count,'MARGIN_PCT rows missing expected % symbol','WARNING');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.PRODUCT_DIM
    WHERE UNIT_COST < 0 OR UNIT_PRICE < 0;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.PRODUCT_DIM','NEGATIVE_VALUE',
                'UNIT_COST/UNIT_PRICE',:v_issue_count,'Rows with negative UNIT_COST or UNIT_PRICE','WARNING');
    END IF;

    -- -------------------------------------------------------------------------
    -- 5. DQ CHECKS: TIME_DIM
    -- -------------------------------------------------------------------------
    v_step := 'DQ_TIME_DIM';

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.TIME_DIM WHERE DATE_KEY IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.TIME_DIM','NULL_CHECK',
                'DATE_KEY',:v_issue_count,'Rows with NULL DATE_KEY','CRITICAL');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count
    FROM (SELECT DATE_KEY FROM SALES_DW.BRONZE.TIME_DIM GROUP BY DATE_KEY HAVING COUNT(*) > 1);
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.TIME_DIM','DUPLICATE_KEY',
                'DATE_KEY',:v_issue_count,'Duplicate DATE_KEY values found','CRITICAL');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.TIME_DIM
    WHERE TRY_TO_DATE(REPLACE(FULL_DATE::VARCHAR,'"','')) IS NULL AND FULL_DATE IS NOT NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.TIME_DIM','INVALID_FORMAT',
                'FULL_DATE',:v_issue_count,'FULL_DATE cannot be parsed as a date','WARNING');
    END IF;

    -- -------------------------------------------------------------------------
    -- 6. DQ CHECKS: LOCATION_DIM
    -- -------------------------------------------------------------------------
    v_step := 'DQ_LOCATION_DIM';

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.LOCATION_DIM WHERE LOCATION_KEY IS NULL;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.LOCATION_DIM','NULL_CHECK',
                'LOCATION_KEY',:v_issue_count,'Rows with NULL LOCATION_KEY','CRITICAL');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count
    FROM (SELECT LOCATION_KEY FROM SALES_DW.BRONZE.LOCATION_DIM GROUP BY LOCATION_KEY HAVING COUNT(*) > 1);
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.LOCATION_DIM','DUPLICATE_KEY',
                'LOCATION_KEY',:v_issue_count,'Duplicate LOCATION_KEY values found','CRITICAL');
    END IF;

    SELECT COUNT(*) INTO :v_issue_count FROM SALES_DW.BRONZE.LOCATION_DIM
    WHERE LATITUDE < -90 OR LATITUDE > 90 OR LONGITUDE < -180 OR LONGITUDE > 180;
    IF (v_issue_count > 0) THEN
        INSERT INTO SALES_DW.AUDIT.DQ_ISSUE_LOG
            (EXECUTION_ID,PROC_NAME,SOURCE_TABLE,CHECK_TYPE,COLUMN_NAME,ISSUE_COUNT,ISSUE_DETAIL,SEVERITY)
        VALUES (:v_execution_id,:v_proc_name,'BRONZE.LOCATION_DIM','RANGE_CHECK',
                'LATITUDE/LONGITUDE',:v_issue_count,'LATITUDE or LONGITUDE outside valid geographic range','WARNING');
    END IF;

    -- -------------------------------------------------------------------------
    -- 7. TRANSFORM: BRONZE -> SILVER
    -- -------------------------------------------------------------------------
    v_step := 'TRANSFORM_SALES_FACT';
    CREATE OR REPLACE TABLE SALES_DW.SILVER.SALES_FACT AS
    SELECT SALES_ID, DATE_KEY, CUSTOMER_KEY, PRODUCT_KEY, LOCATION_KEY,
           QUANTITY, UNIT_PRICE, DISCOUNT_PCT, GROSS_AMOUNT, DISCOUNT_AMOUNT,
           NET_AMOUNT, COST_AMOUNT, GROSS_PROFIT,
           TRIM(CHANNEL)      AS CHANNEL,
           TRIM(ORDER_STATUS) AS ORDER_STATUS,
           ROUND(GROSS_PROFIT / NULLIF(NET_AMOUNT, 0) * 100, 2) AS PROFIT_MARGIN_PCT,
           CURRENT_TIMESTAMP() AS _LOADED_AT,
           'BRONZE.SALES_FACT' AS _SOURCE
    FROM SALES_DW.BRONZE.SALES_FACT;

    v_step := 'TRANSFORM_CUSTOMER_DIM';
    CREATE OR REPLACE TABLE SALES_DW.SILVER.CUSTOMER_DIM AS
    SELECT CUSTOMER_KEY, TRIM(CUSTOMER_ID) AS CUSTOMER_ID,
           TRIM(FIRST_NAME) AS FIRST_NAME, TRIM(LAST_NAME) AS LAST_NAME,
           TRIM(EMAIL) AS EMAIL, TRIM(PHONE) AS PHONE, TRIM(GENDER) AS GENDER,
           AGE, TRIM(AGE_BAND) AS AGE_BAND, TRIM(SEGMENT) AS SEGMENT,
           TRIM(LOYALTY_TIER) AS LOYALTY_TIER,
           TRY_TO_DATE(REPLACE(REGISTRATION_DATE::VARCHAR, '"', '')) AS REGISTRATION_DATE,
           DECODE(IS_ACTIVE, 'Y', TRUE, FALSE) AS IS_ACTIVE,
           CURRENT_TIMESTAMP() AS _LOADED_AT,
           'BRONZE.CUSTOMER_DIM' AS _SOURCE
    FROM SALES_DW.BRONZE.CUSTOMER_DIM;

    v_step := 'TRANSFORM_TIME_DIM';
    CREATE OR REPLACE TABLE SALES_DW.SILVER.TIME_DIM AS
    SELECT DATE_KEY,
           TRY_TO_DATE(REPLACE(FULL_DATE::VARCHAR, '"', '')) AS FULL_DATE,
           DAY_OF_WEEK, TRIM(DAY_NAME) AS DAY_NAME, DAY_OF_MONTH, DAY_OF_YEAR,
           WEEK_OF_YEAR, MONTH_NUM, TRIM(MONTH_NAME) AS MONTH_NAME,
           TRIM(MONTH_SHORT) AS MONTH_SHORT, TRIM(QUARTER) AS QUARTER,
           TRIM(QUARTER_NAME) AS QUARTER_NAME, YEAR,
           TRIM(FISCAL_YEAR) AS FISCAL_YEAR, TRIM(FISCAL_QUARTER) AS FISCAL_QUARTER,
           DECODE(IS_WEEKEND, 'Y', TRUE, FALSE) AS IS_WEEKEND,
           DECODE(IS_HOLIDAY, 'Y', TRUE, FALSE) AS IS_HOLIDAY,
           TRIM(SEASON) AS SEASON,
           CURRENT_TIMESTAMP() AS _LOADED_AT,
           'BRONZE.TIME_DIM' AS _SOURCE
    FROM SALES_DW.BRONZE.TIME_DIM;

    v_step := 'TRANSFORM_PRODUCT_DIM';
    CREATE OR REPLACE TABLE SALES_DW.SILVER.PRODUCT_DIM AS
    SELECT PRODUCT_KEY, TRIM(PRODUCT_ID) AS PRODUCT_ID,
           TRIM(PRODUCT_NAME) AS PRODUCT_NAME, TRIM(CATEGORY) AS CATEGORY,
           TRIM(SUB_CATEGORY) AS SUB_CATEGORY, TRIM(BRAND) AS BRAND, TRIM(SKU) AS SKU,
           UNIT_COST, UNIT_PRICE,
           TRY_TO_DOUBLE(REPLACE(MARGIN_PCT, '%', '')) AS MARGIN_PCT_NUM,
           WEIGHT_KG,
           DECODE(IN_STOCK,  'Y', TRUE, FALSE) AS IN_STOCK,
           TRY_TO_DATE(REPLACE(LAUNCH_DATE::VARCHAR, '"', '')) AS LAUNCH_DATE,
           DECODE(IS_ACTIVE, 'Y', TRUE, FALSE) AS IS_ACTIVE,
           CURRENT_TIMESTAMP() AS _LOADED_AT,
           'BRONZE.PRODUCT_DIM' AS _SOURCE
    FROM SALES_DW.BRONZE.PRODUCT_DIM;

    v_step := 'TRANSFORM_LOCATION_DIM';
    CREATE OR REPLACE TABLE SALES_DW.SILVER.LOCATION_DIM AS
    SELECT LOCATION_KEY, TRIM(LOCATION_ID) AS LOCATION_ID,
           TRIM(STORE_NAME) AS STORE_NAME, TRIM(ADDRESS) AS ADDRESS,
           TRIM(CITY) AS CITY, TRIM(STATE) AS STATE, TRIM(STATE_CODE) AS STATE_CODE,
           TRIM(ZIP_CODE) AS ZIP_CODE, TRIM(COUNTRY) AS COUNTRY,
           TRIM(COUNTRY_CODE) AS COUNTRY_CODE, TRIM(REGION) AS REGION,
           TRIM(DISTRICT) AS DISTRICT, TRIM(STORE_TYPE) AS STORE_TYPE,
           LATITUDE, LONGITUDE,
           DECODE(IS_ACTIVE, 'Y', TRUE, FALSE) AS IS_ACTIVE,
           CURRENT_TIMESTAMP() AS _LOADED_AT,
           'BRONZE.LOCATION_DIM' AS _SOURCE
    FROM SALES_DW.BRONZE.LOCATION_DIM;

    -- -------------------------------------------------------------------------
    -- 8. ROW COUNT
    -- -------------------------------------------------------------------------
    v_step := 'ROW_COUNT';
    SELECT SUM(cnt) INTO :v_rows_total
    FROM (
        SELECT COUNT(*) AS cnt FROM SALES_DW.SILVER.SALES_FACT    UNION ALL
        SELECT COUNT(*)         FROM SALES_DW.SILVER.CUSTOMER_DIM  UNION ALL
        SELECT COUNT(*)         FROM SALES_DW.SILVER.TIME_DIM      UNION ALL
        SELECT COUNT(*)         FROM SALES_DW.SILVER.PRODUCT_DIM   UNION ALL
        SELECT COUNT(*)         FROM SALES_DW.SILVER.LOCATION_DIM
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
