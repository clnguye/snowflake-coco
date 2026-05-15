-- =============================================================================
-- 03_bronze_tables.sql
-- Creates all 5 raw ingestion tables in SALES_DW.BRONZE
-- Data types match source CSV exactly - no transformations applied
-- =============================================================================

USE SCHEMA SALES_DW.BRONZE;

-- ── SALES_FACT ────────────────────────────────────────────────────────────────
CREATE OR REPLACE TABLE SALES_DW.BRONZE.SALES_FACT (
    SALES_ID         NUMBER,
    DATE_KEY         NUMBER,
    CUSTOMER_KEY     NUMBER,
    PRODUCT_KEY      NUMBER,
    LOCATION_KEY     NUMBER,
    QUANTITY         NUMBER,
    UNIT_PRICE       FLOAT,
    DISCOUNT_PCT     FLOAT,
    GROSS_AMOUNT     FLOAT,
    DISCOUNT_AMOUNT  FLOAT,
    NET_AMOUNT       FLOAT,
    COST_AMOUNT      FLOAT,
    GROSS_PROFIT     FLOAT,
    CHANNEL          VARCHAR(50),
    ORDER_STATUS     VARCHAR(50)
)
COMMENT = 'BRONZE: Raw sales fact data ingested from SALES_FACT.csv';

-- ── CUSTOMER_DIM ──────────────────────────────────────────────────────────────
CREATE OR REPLACE TABLE SALES_DW.BRONZE.CUSTOMER_DIM (
    CUSTOMER_KEY       NUMBER,
    CUSTOMER_ID        VARCHAR(20),
    FIRST_NAME         VARCHAR(100),
    LAST_NAME          VARCHAR(100),
    EMAIL              VARCHAR(200),
    PHONE              VARCHAR(30),
    GENDER             VARCHAR(20),
    AGE                NUMBER,
    AGE_BAND           VARCHAR(20),
    SEGMENT            VARCHAR(50),
    LOYALTY_TIER       VARCHAR(30),
    REGISTRATION_DATE  DATE,
    IS_ACTIVE          VARCHAR(1)      -- raw Y/N flag, cast to BOOLEAN in SILVER
)
COMMENT = 'BRONZE: Raw customer dimension data ingested from CUSTOMER_DIM.csv';

-- ── TIME_DIM ──────────────────────────────────────────────────────────────────
CREATE OR REPLACE TABLE SALES_DW.BRONZE.TIME_DIM (
    DATE_KEY        NUMBER,
    FULL_DATE       DATE,
    DAY_OF_WEEK     NUMBER,
    DAY_NAME        VARCHAR(20),
    DAY_OF_MONTH    NUMBER,
    DAY_OF_YEAR     NUMBER,
    WEEK_OF_YEAR    NUMBER,
    MONTH_NUM       NUMBER,
    MONTH_NAME      VARCHAR(20),
    MONTH_SHORT     VARCHAR(5),
    QUARTER         VARCHAR(5),
    QUARTER_NAME    VARCHAR(20),
    YEAR            NUMBER,
    FISCAL_YEAR     VARCHAR(10),
    FISCAL_QUARTER  VARCHAR(5),
    IS_WEEKEND      VARCHAR(1),     -- raw Y/N flag
    IS_HOLIDAY      VARCHAR(1),     -- raw Y/N flag
    SEASON          VARCHAR(20)
)
COMMENT = 'BRONZE: Raw time dimension data ingested from TIME_DIM.csv';

-- ── PRODUCT_DIM ───────────────────────────────────────────────────────────────
CREATE OR REPLACE TABLE SALES_DW.BRONZE.PRODUCT_DIM (
    PRODUCT_KEY   NUMBER,
    PRODUCT_ID    VARCHAR(20),
    PRODUCT_NAME  VARCHAR(200),
    CATEGORY      VARCHAR(100),
    SUB_CATEGORY  VARCHAR(100),
    BRAND         VARCHAR(100),
    SKU           VARCHAR(50),
    UNIT_COST     FLOAT,
    UNIT_PRICE    FLOAT,
    MARGIN_PCT    VARCHAR(10),     -- raw string e.g. "43.3%", cast to FLOAT in SILVER
    WEIGHT_KG     FLOAT,
    IN_STOCK      VARCHAR(1),     -- raw Y/N flag
    LAUNCH_DATE   DATE,
    IS_ACTIVE     VARCHAR(1)      -- raw Y/N flag
)
COMMENT = 'BRONZE: Raw product dimension data ingested from PRODUCT_DIM.csv';

-- ── LOCATION_DIM ──────────────────────────────────────────────────────────────
CREATE OR REPLACE TABLE SALES_DW.BRONZE.LOCATION_DIM (
    LOCATION_KEY  NUMBER,
    LOCATION_ID   VARCHAR(20),
    STORE_NAME    VARCHAR(200),
    ADDRESS       VARCHAR(300),
    CITY          VARCHAR(100),
    STATE         VARCHAR(100),
    STATE_CODE    VARCHAR(5),
    ZIP_CODE      VARCHAR(20),
    COUNTRY       VARCHAR(100),
    COUNTRY_CODE  VARCHAR(5),
    REGION        VARCHAR(100),
    DISTRICT      VARCHAR(100),
    STORE_TYPE    VARCHAR(50),
    LATITUDE      FLOAT,
    LONGITUDE     FLOAT,
    IS_ACTIVE     VARCHAR(1)      -- raw Y/N flag
)
COMMENT = 'BRONZE: Raw location dimension data ingested from LOCATION_DIM.csv';
