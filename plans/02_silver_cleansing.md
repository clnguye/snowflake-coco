# Plan 02 - SILVER Layer Cleansing & Standardization (Medallion Architecture)

**Date:** 2026-05-15
**Database:** SALES_DW
**Layer:** SILVER - Cleansed & Conformed Data

---

## Overview

Transform raw BRONZE tables into clean, properly typed SILVER tables using
CREATE TABLE AS SELECT (CTAS). Fixes triple-quoted date strings, converts Y/N
flags to BOOLEAN, strips % from MARGIN_PCT, TRIMs all VARCHAR fields,
and adds audit columns to every table. Row counts must match BRONZE exactly.

---

## Architecture

```
SALES_DW
  +-- BRONZE   Raw ingestion zone
  +-- SILVER   Cleansed and conformed data  (this plan)
  +-- GOLD     Aggregated, business-ready marts
```

---

## Data Quality Issues Found in BRONZE

| Table        | Column(s)              | Issue                                  | Fix                                  |
|--------------|------------------------|----------------------------------------|--------------------------------------|
| CUSTOMER_DIM | REGISTRATION_DATE      | Triple-quoted date string in raw CSV   | REPLACE quotes + TRY_TO_DATE         |
| CUSTOMER_DIM | IS_ACTIVE              | VARCHAR(1) Y/N flag                    | DECODE to BOOLEAN                    |
| TIME_DIM     | FULL_DATE              | Triple-quoted date string in raw CSV   | REPLACE quotes + TRY_TO_DATE         |
| TIME_DIM     | IS_WEEKEND, IS_HOLIDAY | VARCHAR(1) Y/N flags                   | DECODE to BOOLEAN                    |
| PRODUCT_DIM  | LAUNCH_DATE            | Triple-quoted date string in raw CSV   | REPLACE quotes + TRY_TO_DATE         |
| PRODUCT_DIM  | MARGIN_PCT             | String with % suffix e.g. 43.3%        | REPLACE % + TRY_TO_DOUBLE            |
| PRODUCT_DIM  | IS_ACTIVE, IN_STOCK    | VARCHAR(1) Y/N flags                   | DECODE to BOOLEAN                    |
| LOCATION_DIM | IS_ACTIVE              | VARCHAR(1) Y/N flag                    | DECODE to BOOLEAN                    |
| SALES_FACT   | CHANNEL, ORDER_STATUS  | Potential leading/trailing whitespace  | TRIM()                               |
| ALL TABLES   | --                     | No audit trail on raw tables           | Add _LOADED_AT, _SOURCE              |

---

## Transformation Patterns

```sql
-- Fix triple-quoted date strings
TRY_TO_DATE(REPLACE(col::VARCHAR, '"', ''))

-- Y/N flag to BOOLEAN
DECODE(col, 'Y', TRUE, FALSE)

-- Strip % and cast to FLOAT
TRY_TO_DOUBLE(REPLACE(MARGIN_PCT, '%', ''))

-- Audit columns (every table)
CURRENT_TIMESTAMP()  AS _LOADED_AT
'BRONZE.TABLE_NAME'  AS _SOURCE
```

---

## Step 1 - SILVER.SALES_FACT

Source: SALES_DW.BRONZE.SALES_FACT

Transformations:
- TRIM(CHANNEL), TRIM(ORDER_STATUS)
- Derive PROFIT_MARGIN_PCT = ROUND(GROSS_PROFIT / NULLIF(NET_AMOUNT, 0) * 100, 2)
- Add _LOADED_AT TIMESTAMP_NTZ, _SOURCE VARCHAR

---

## Step 2 - SILVER.CUSTOMER_DIM

Source: SALES_DW.BRONZE.CUSTOMER_DIM

Transformations:
- REGISTRATION_DATE -> TRY_TO_DATE(REPLACE(col::VARCHAR, '"', ''))   type: DATE
- IS_ACTIVE         -> DECODE(IS_ACTIVE, 'Y', TRUE, FALSE)            type: BOOLEAN
- TRIM on: FIRST_NAME, LAST_NAME, EMAIL, PHONE, GENDER, AGE_BAND, SEGMENT, LOYALTY_TIER
- Add _LOADED_AT, _SOURCE

---

## Step 3 - SILVER.TIME_DIM

Source: SALES_DW.BRONZE.TIME_DIM

Transformations:
- FULL_DATE   -> TRY_TO_DATE(REPLACE(col::VARCHAR, '"', ''))   type: DATE
- IS_WEEKEND  -> DECODE(IS_WEEKEND, 'Y', TRUE, FALSE)           type: BOOLEAN
- IS_HOLIDAY  -> DECODE(IS_HOLIDAY, 'Y', TRUE, FALSE)           type: BOOLEAN
- Add _LOADED_AT, _SOURCE

---

## Step 4 - SILVER.PRODUCT_DIM

Source: SALES_DW.BRONZE.PRODUCT_DIM

Transformations:
- LAUNCH_DATE    -> TRY_TO_DATE(REPLACE(col::VARCHAR, '"', ''))  type: DATE
- MARGIN_PCT_NUM -> TRY_TO_DOUBLE(REPLACE(MARGIN_PCT, '%', ''))  type: FLOAT (renamed)
- IS_ACTIVE      -> DECODE(IS_ACTIVE, 'Y', TRUE, FALSE)          type: BOOLEAN
- IN_STOCK       -> DECODE(IN_STOCK,  'Y', TRUE, FALSE)          type: BOOLEAN
- TRIM on: PRODUCT_NAME, CATEGORY, SUB_CATEGORY, BRAND, SKU
- Add _LOADED_AT, _SOURCE

---

## Step 5 - SILVER.LOCATION_DIM

Source: SALES_DW.BRONZE.LOCATION_DIM

Transformations:
- IS_ACTIVE -> DECODE(IS_ACTIVE, 'Y', TRUE, FALSE)   type: BOOLEAN
- TRIM on: STORE_NAME, ADDRESS, CITY, STATE, COUNTRY, REGION, DISTRICT, STORE_TYPE
- Add _LOADED_AT, _SOURCE

---

## Audit Columns Added to All Tables

| Column     | Type           | Value                 |
|------------|----------------|-----------------------|
| _LOADED_AT | TIMESTAMP_NTZ  | CURRENT_TIMESTAMP()   |
| _SOURCE    | VARCHAR(100)   | 'BRONZE.<table_name>' |

---

## Verification

```sql
SELECT 'SALES_FACT'   AS tbl, COUNT(*) FROM SALES_DW.SILVER.SALES_FACT    UNION ALL
SELECT 'CUSTOMER_DIM' AS tbl, COUNT(*) FROM SALES_DW.SILVER.CUSTOMER_DIM  UNION ALL
SELECT 'TIME_DIM'     AS tbl, COUNT(*) FROM SALES_DW.SILVER.TIME_DIM      UNION ALL
SELECT 'PRODUCT_DIM'  AS tbl, COUNT(*) FROM SALES_DW.SILVER.PRODUCT_DIM   UNION ALL
SELECT 'LOCATION_DIM' AS tbl, COUNT(*) FROM SALES_DW.SILVER.LOCATION_DIM;
```

Expected row counts (must match BRONZE):

| Table               | Expected |
|---------------------|----------|
| SILVER.SALES_FACT   | 20       |
| SILVER.CUSTOMER_DIM | 10       |
| SILVER.TIME_DIM     | 20       |
| SILVER.PRODUCT_DIM  | 10       |
| SILVER.LOCATION_DIM | 10       |

Spot-checks:
- CUSTOMER_DIM.IS_ACTIVE: only TRUE/FALSE, no NULLs
- PRODUCT_DIM.MARGIN_PCT_NUM: FLOAT with no NULLs
- TIME_DIM.FULL_DATE: valid DATE, no NULLs

---

## Next Step

See `03_gold_aggregations.md` - GOLD layer aggregations and mart tables.
