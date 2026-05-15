# Plan 01 - BRONZE Layer Setup (Medallion Architecture)

**Date:** 2026-05-15
**Database:** SALES_DW
**Layer:** BRONZE - Raw Ingestion

---

## Overview

Create the `SALES_DW` database with three medallion schemas (BRONZE / SILVER / GOLD),
upload raw CSV files to an internal Snowflake stage, define typed tables in BRONZE,
and load all data via COPY INTO. BRONZE stores raw data exactly as received from source.

---

## Architecture

```
SALES_DW
  +-- BRONZE   Raw ingestion zone  (this plan)
  +-- SILVER   Cleansed and conformed data
  +-- GOLD     Aggregated, business-ready marts
```

---

## Source Files

| File             | Rows | Description                                |
|------------------|------|--------------------------------------------|
| SALES_FACT.csv   |   20 | Sales transactions: measures + FK keys     |
| CUSTOMER_DIM.csv |   10 | Customer demographics and loyalty tiers    |
| TIME_DIM.csv     |   20 | Date dimension with fiscal/seasonal attrs  |
| PRODUCT_DIM.csv  |   10 | Product catalog with pricing/category info |
| LOCATION_DIM.csv |   10 | Store locations with lat/lon coordinates   |

---

## Step 1 - Create Database and Medallion Schemas

```sql
CREATE DATABASE IF NOT EXISTS SALES_DW;
CREATE SCHEMA IF NOT EXISTS SALES_DW.BRONZE;
CREATE SCHEMA IF NOT EXISTS SALES_DW.SILVER;
CREATE SCHEMA IF NOT EXISTS SALES_DW.GOLD;
```

---

## Step 2 - Create Internal Stage

```sql
CREATE OR REPLACE STAGE SALES_DW.BRONZE.RAW_STAGE
  FILE_FORMAT = (
    TYPE                         = 'CSV'
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    SKIP_HEADER                  = 1
    NULL_IF                      = ('', 'NULL')
    EMPTY_FIELD_AS_NULL          = TRUE
  )
  COMMENT = 'Internal stage for raw CSV ingestion into BRONZE layer';
```

---

## Step 3 - PUT CSV Files to Stage

```sql
PUT file://C:/Users/.../SALES_FACT.csv    @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;
PUT file://C:/Users/.../CUSTOMER_DIM.csv  @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;
PUT file://C:/Users/.../TIME_DIM.csv      @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;
PUT file://C:/Users/.../PRODUCT_DIM.csv   @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;
PUT file://C:/Users/.../LOCATION_DIM.csv  @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;
```
All files compressed to GZIP and uploaded successfully.

---

## Step 4 - BRONZE Table Schemas

### BRONZE.SALES_FACT
SALES_ID NUMBER, DATE_KEY NUMBER, CUSTOMER_KEY NUMBER, PRODUCT_KEY NUMBER, LOCATION_KEY NUMBER,
QUANTITY NUMBER, UNIT_PRICE FLOAT, DISCOUNT_PCT FLOAT, GROSS_AMOUNT FLOAT, DISCOUNT_AMOUNT FLOAT,
NET_AMOUNT FLOAT, COST_AMOUNT FLOAT, GROSS_PROFIT FLOAT, CHANNEL VARCHAR(50), ORDER_STATUS VARCHAR(50)

### BRONZE.CUSTOMER_DIM
CUSTOMER_KEY NUMBER, CUSTOMER_ID VARCHAR(20), FIRST_NAME VARCHAR(100), LAST_NAME VARCHAR(100),
EMAIL VARCHAR(200), PHONE VARCHAR(30), GENDER VARCHAR(20), AGE NUMBER, AGE_BAND VARCHAR(20),
SEGMENT VARCHAR(50), LOYALTY_TIER VARCHAR(30), REGISTRATION_DATE DATE, IS_ACTIVE VARCHAR(1)

### BRONZE.TIME_DIM
DATE_KEY NUMBER, FULL_DATE DATE, DAY_OF_WEEK NUMBER, DAY_NAME VARCHAR(20), DAY_OF_MONTH NUMBER,
DAY_OF_YEAR NUMBER, WEEK_OF_YEAR NUMBER, MONTH_NUM NUMBER, MONTH_NAME VARCHAR(20), MONTH_SHORT VARCHAR(5),
QUARTER VARCHAR(5), QUARTER_NAME VARCHAR(20), YEAR NUMBER, FISCAL_YEAR VARCHAR(10),
FISCAL_QUARTER VARCHAR(5), IS_WEEKEND VARCHAR(1), IS_HOLIDAY VARCHAR(1), SEASON VARCHAR(20)

### BRONZE.PRODUCT_DIM
PRODUCT_KEY NUMBER, PRODUCT_ID VARCHAR(20), PRODUCT_NAME VARCHAR(200), CATEGORY VARCHAR(100),
SUB_CATEGORY VARCHAR(100), BRAND VARCHAR(100), SKU VARCHAR(50), UNIT_COST FLOAT, UNIT_PRICE FLOAT,
MARGIN_PCT VARCHAR(10), WEIGHT_KG FLOAT, IN_STOCK VARCHAR(1), LAUNCH_DATE DATE, IS_ACTIVE VARCHAR(1)

### BRONZE.LOCATION_DIM
LOCATION_KEY NUMBER, LOCATION_ID VARCHAR(20), STORE_NAME VARCHAR(200), ADDRESS VARCHAR(300),
CITY VARCHAR(100), STATE VARCHAR(100), STATE_CODE VARCHAR(5), ZIP_CODE VARCHAR(20),
COUNTRY VARCHAR(100), COUNTRY_CODE VARCHAR(5), REGION VARCHAR(100), DISTRICT VARCHAR(100),
STORE_TYPE VARCHAR(50), LATITUDE FLOAT, LONGITUDE FLOAT, IS_ACTIVE VARCHAR(1)

---

## Step 5 - COPY INTO (all 5 tables)

```sql
COPY INTO SALES_DW.BRONZE.<TABLE>
  FROM @SALES_DW.BRONZE.RAW_STAGE/<file>.csv.gz
  FILE_FORMAT = (TYPE='CSV' SKIP_HEADER=1 EMPTY_FIELD_AS_NULL=TRUE)
  ON_ERROR = 'ABORT_STATEMENT';
```

---

## Verification - Row Counts

| Table               | Rows Loaded | Errors |
|---------------------|-------------|--------|
| BRONZE.SALES_FACT   | 20          | 0      |
| BRONZE.CUSTOMER_DIM | 10          | 0      |
| BRONZE.TIME_DIM     | 20          | 0      |
| BRONZE.PRODUCT_DIM  | 10          | 0      |
| BRONZE.LOCATION_DIM | 10          | 0      |

All files loaded successfully with zero errors.

---

## Next Step

See `02_silver_cleansing.md` - SILVER layer cleansing and standardization.
