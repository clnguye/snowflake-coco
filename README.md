# SALES_DW — Medallion Architecture Project Summary

**Date:** 2026-05-15
**Database:** SALES_DW
**Author:** CoCo (Cortex Code)

---

## Project Overview

End-to-end data warehouse built on Snowflake using the Medallion Architecture pattern.
Raw CSV files are ingested into BRONZE, cleansed into SILVER, and aggregated into GOLD.
The full pipeline is orchestrated by production-grade stored procedures with DQ checks,
error logging, and execution statistics tracked in a dedicated AUDIT schema.

---

## Architecture

```
SALES_DW
  +-- BRONZE   Raw ingestion zone        (5 tables + 1 internal stage)
  +-- SILVER   Cleansed & conformed data  (5 tables)
  +-- GOLD     Aggregated KPI marts       (4 tables)
  +-- AUDIT    Pipeline observability     (3 tables)
```

---

## Source Files

| File | Rows | Description |
|---|---|---|
| SALES_FACT.csv | 20 | Sales transactions with measures and FK keys |
| CUSTOMER_DIM.csv | 10 | Customer demographics and loyalty tiers |
| TIME_DIM.csv | 20 | Date dimension with fiscal and seasonal attributes |
| PRODUCT_DIM.csv | 10 | Product catalog with pricing and category info |
| LOCATION_DIM.csv | 10 | Store locations with lat/lon coordinates |

---

## Layer: BRONZE (Raw Ingestion)

**Schema:** SALES_DW.BRONZE

### Internal Stage
| Object | Description |
|---|---|
| RAW_STAGE | CSV internal stage (GZIP compressed, skip_header=1) |

### Tables
| Table | Rows | Key Columns |
|---|---|---|
| BRONZE.SALES_FACT | 20 | SALES_ID, DATE_KEY, CUSTOMER_KEY, PRODUCT_KEY, LOCATION_KEY, measures |
| BRONZE.CUSTOMER_DIM | 10 | CUSTOMER_KEY, EMAIL, SEGMENT, LOYALTY_TIER, IS_ACTIVE VARCHAR(1) |
| BRONZE.TIME_DIM | 20 | DATE_KEY, FULL_DATE, IS_WEEKEND/IS_HOLIDAY VARCHAR(1) |
| BRONZE.PRODUCT_DIM | 10 | PRODUCT_KEY, CATEGORY, MARGIN_PCT VARCHAR(10), IN_STOCK VARCHAR(1) |
| BRONZE.LOCATION_DIM | 10 | LOCATION_KEY, REGION, STORE_TYPE, LATITUDE, LONGITUDE |

### How Data Was Loaded
```sql
-- Upload files
PUT file://.../<file>.csv @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;

-- Load tables
COPY INTO SALES_DW.BRONZE.<TABLE>
  FROM @SALES_DW.BRONZE.RAW_STAGE/<file>.csv.gz
  FILE_FORMAT = (TYPE='CSV' SKIP_HEADER=1 EMPTY_FIELD_AS_NULL=TRUE)
  ON_ERROR = 'ABORT_STATEMENT';
```

---

## Layer: SILVER (Cleansed & Conformed)

**Schema:** SALES_DW.SILVER

### Data Quality Issues Fixed
| Table | Column | Issue | Fix |
|---|---|---|---|
| CUSTOMER_DIM | REGISTRATION_DATE | Triple-quoted string e.g. """2021-03-15""" | TRY_TO_DATE(REPLACE(col,'"','')) |
| CUSTOMER_DIM | IS_ACTIVE | VARCHAR Y/N | DECODE to BOOLEAN |
| TIME_DIM | FULL_DATE | Triple-quoted string | TRY_TO_DATE(REPLACE(col,'"','')) |
| TIME_DIM | IS_WEEKEND, IS_HOLIDAY | VARCHAR Y/N | DECODE to BOOLEAN |
| PRODUCT_DIM | LAUNCH_DATE | Triple-quoted string | TRY_TO_DATE(REPLACE(col,'"','')) |
| PRODUCT_DIM | MARGIN_PCT | String with % e.g. 43.3% | TRY_TO_DOUBLE(REPLACE(col,'%','')) -> MARGIN_PCT_NUM |
| PRODUCT_DIM | IS_ACTIVE, IN_STOCK | VARCHAR Y/N | DECODE to BOOLEAN |
| LOCATION_DIM | IS_ACTIVE | VARCHAR Y/N | DECODE to BOOLEAN |
| SALES_FACT | CHANNEL, ORDER_STATUS | Whitespace | TRIM() |
| ALL TABLES | -- | No audit trail | Added _LOADED_AT TIMESTAMP_NTZ, _SOURCE VARCHAR |

### New Column Added
| Table | Column | Formula |
|---|---|---|
| SILVER.SALES_FACT | PROFIT_MARGIN_PCT | ROUND(GROSS_PROFIT / NULLIF(NET_AMOUNT,0) * 100, 2) |

### Tables
| Table | Rows |
|---|---|
| SILVER.SALES_FACT | 20 |
| SILVER.CUSTOMER_DIM | 10 |
| SILVER.TIME_DIM | 20 |
| SILVER.PRODUCT_DIM | 10 |
| SILVER.LOCATION_DIM | 10 |

---

## Layer: GOLD (Aggregated KPI Marts)

**Schema:** SALES_DW.GOLD

### Shared KPI Measures (all marts)
TOTAL_ORDERS, TOTAL_QUANTITY, TOTAL_GROSS_AMOUNT, TOTAL_DISCOUNT_AMOUNT,
TOTAL_NET_REVENUE, TOTAL_COST, TOTAL_GROSS_PROFIT, AVG_PROFIT_MARGIN_PCT,
_LOADED_AT, _SOURCE

### Marts
| Table | Grain | Rows | Business Question |
|---|---|---|---|
| GOLD.SALES_BY_CHANNEL | Year + Quarter + Month + Channel | 6 | Online vs In-Store vs Partner trends |
| GOLD.SALES_BY_PRODUCT | Category + Sub-Category + Brand | 10 | Category and brand profitability |
| GOLD.SALES_BY_REGION | Region + Store Type | 5 | Geographic revenue performance |
| GOLD.SALES_BY_CUSTOMER_SEGMENT | Segment + Loyalty Tier | 7 | Customer value by loyalty tier |

### Revenue Sanity Check
GOLD total net revenue = SILVER total net revenue = **$5,051.51** (verified)

---

## Layer: AUDIT (Pipeline Observability)

**Schema:** SALES_DW.AUDIT

| Table | Description |
|---|---|
| PROC_EXECUTION_LOG | One row per SP run: EXECUTION_ID, PROC_NAME, STATUS, START_TIME, END_TIME, RUNTIME_SECONDS, ROWS_PROCESSED, ERROR_MESSAGE |
| ERROR_LOG | Runtime exceptions: EXECUTION_ID, PROC_NAME, ERROR_STEP, SQLCODE, SQLERRM |
| DQ_ISSUE_LOG | DQ violations: EXECUTION_ID, SOURCE_TABLE, CHECK_TYPE, COLUMN_NAME, ISSUE_COUNT, SEVERITY, ISSUE_DETAIL |

---

## Stored Procedures

### SALES_DW.BRONZE.SP_BRONZE_TO_SILVER
Transforms BRONZE -> SILVER with full DQ validation.

**DQ Checks (20 total):**
- SALES_FACT: NULL keys, duplicate SALES_ID, negative amounts, referential integrity (4 FK checks)
- CUSTOMER_DIM: NULL key/email, duplicate key, unparseable date
- PRODUCT_DIM: NULL key/name, duplicate key, MARGIN_PCT format, negative prices
- TIME_DIM: NULL DATE_KEY, duplicate key, unparseable FULL_DATE
- LOCATION_DIM: NULL key, duplicate key, lat/lon range check

```sql
CALL SALES_DW.BRONZE.SP_BRONZE_TO_SILVER();
-- Returns: SUCCESS: 70 rows processed in 9.589s. Execution ID: 1
```

### SALES_DW.SILVER.SP_SILVER_TO_GOLD
Transforms SILVER -> GOLD with DQ validation and post-load revenue sanity check.

**DQ Checks (7 + 1 sanity):**
- SALES_FACT: NULL channel/status, NULL FK columns, negative NET_AMOUNT
- CUSTOMER_DIM: NULL SEGMENT/LOYALTY_TIER
- PRODUCT_DIM: NULL CATEGORY/BRAND, NULL MARGIN_PCT_NUM
- LOCATION_DIM: NULL REGION/STORE_TYPE
- Post-load: GOLD total revenue must equal SILVER total revenue

```sql
CALL SALES_DW.SILVER.SP_SILVER_TO_GOLD();
-- Returns: SUCCESS: 28 rows processed in 6.622s. Execution ID: 101
```

---

## Running the Full Pipeline

```sql
-- Step 1: Load raw files to stage (one-time or on new data arrival)
PUT file://.../<file>.csv @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;

-- Step 2: Run pipeline
CALL SALES_DW.BRONZE.SP_BRONZE_TO_SILVER();
CALL SALES_DW.SILVER.SP_SILVER_TO_GOLD();

-- Step 3: Monitor
SELECT * FROM SALES_DW.AUDIT.PROC_EXECUTION_LOG ORDER BY CREATED_AT DESC;
SELECT * FROM SALES_DW.AUDIT.DQ_ISSUE_LOG       ORDER BY CREATED_AT DESC;
SELECT * FROM SALES_DW.AUDIT.ERROR_LOG           ORDER BY CREATED_AT DESC;
```

---

## Viewing SP Code in Snowsight

**UI:** Snowsight -> Data -> SALES_DW -> BRONZE/SILVER -> Procedures

**SQL:**
```sql
SELECT GET_DDL('PROCEDURE', 'SALES_DW.BRONZE.SP_BRONZE_TO_SILVER()');
SELECT GET_DDL('PROCEDURE', 'SALES_DW.SILVER.SP_SILVER_TO_GOLD()');
```

---

## Test Run Results (2026-05-15)

| Execution ID | Procedure | Status | Runtime (s) | Rows | DQ Issues | Errors |
|---|---|---|---|---|---|---|
| 1 | SP_BRONZE_TO_SILVER | SUCCESS | 9.589 | 70 | 0 | 0 |
| 101 | SP_SILVER_TO_GOLD | SUCCESS | 6.622 | 28 | 0 | 0 |

---

## Plan Documents

| File | Description |
|---|---|
| plans/01_bronze_setup.md | BRONZE layer setup: database, schemas, stage, tables, COPY INTO |
| plans/02_silver_cleansing.md | SILVER layer: DQ issues found, transformations applied |
| plans/03_gold_aggregations.md | GOLD layer: mart design, KPI measures, verification |
| plans/04_stored_procedures.md | Stored procedures: SP flow, DQ check catalogue, test results |

---

## Possible Next Steps

- **Snowflake Tasks** — schedule SP pipeline to run automatically on a cron
- **Dynamic Tables** — auto-refresh BRONZE -> SILVER -> GOLD on data arrival
- **Cortex Analyst** — natural language querying on GOLD marts via semantic view
- **Streamlit in Snowflake** — build a native dashboard on top of GOLD layer
