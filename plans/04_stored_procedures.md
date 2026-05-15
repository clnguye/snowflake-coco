# Plan 04 - Production-Grade Stored Procedures with Error & DQ Logging

**Date:** 2026-05-15
**Database:** SALES_DW
**Layer:** All layers (BRONZE -> SILVER -> GOLD)

---

## Overview

Two production-grade Snowflake SQL stored procedures replace the manual CTAS approach.
Every run is tracked in AUDIT tables: DQ violations, runtime errors, and execution stats.

---

## New Objects Created

### Schema
- SALES_DW.AUDIT

### Audit Tables

| Table | Purpose |
|---|---|
| AUDIT.PROC_EXECUTION_LOG | One row per SP run: status, start/end time, runtime, rows processed |
| AUDIT.ERROR_LOG | Runtime exceptions: step, SQLCODE, SQLERRM |
| AUDIT.DQ_ISSUE_LOG | Data quality violations: check type, column, issue count, severity |

### Stored Procedures

| Procedure | Location | Description |
|---|---|---|
| SP_BRONZE_TO_SILVER | SALES_DW.BRONZE | 20 DQ checks + 5 table transforms |
| SP_SILVER_TO_GOLD   | SALES_DW.SILVER | 7 DQ checks + 4 mart builds + revenue sanity check |

---

## SP Flow (both procedures)

```
1. INSERT into PROC_EXECUTION_LOG (status=RUNNING)
2. Run all DQ checks -> INSERT violations into DQ_ISSUE_LOG
3. Execute transforms (CREATE OR REPLACE TABLE AS SELECT)
4. Count total rows processed
5. UPDATE PROC_EXECUTION_LOG (status=SUCCESS, end_time, runtime, rows_processed)

EXCEPTION WHEN OTHER THEN:
  INSERT into ERROR_LOG (step, SQLCODE, SQLERRM)
  UPDATE PROC_EXECUTION_LOG (status=FAILED, error_message)
  RAISE (re-throw for caller visibility)
```

---

## DQ Checks: SP_BRONZE_TO_SILVER (20 checks)

| Table | Check | Type | Severity |
|---|---|---|---|
| SALES_FACT | NULL key columns | NULL_CHECK | CRITICAL |
| SALES_FACT | Duplicate SALES_ID | DUPLICATE_KEY | CRITICAL |
| SALES_FACT | Negative NET_AMOUNT/GROSS_AMOUNT | NEGATIVE_VALUE | WARNING |
| SALES_FACT | CUSTOMER_KEY not in CUSTOMER_DIM | REF_INTEGRITY | CRITICAL |
| SALES_FACT | PRODUCT_KEY not in PRODUCT_DIM | REF_INTEGRITY | CRITICAL |
| SALES_FACT | DATE_KEY not in TIME_DIM | REF_INTEGRITY | CRITICAL |
| SALES_FACT | LOCATION_KEY not in LOCATION_DIM | REF_INTEGRITY | CRITICAL |
| CUSTOMER_DIM | NULL CUSTOMER_KEY or EMAIL | NULL_CHECK | CRITICAL |
| CUSTOMER_DIM | Duplicate CUSTOMER_KEY | DUPLICATE_KEY | CRITICAL |
| CUSTOMER_DIM | REGISTRATION_DATE unparseable | INVALID_FORMAT | WARNING |
| PRODUCT_DIM | NULL PRODUCT_KEY or PRODUCT_NAME | NULL_CHECK | CRITICAL |
| PRODUCT_DIM | Duplicate PRODUCT_KEY | DUPLICATE_KEY | CRITICAL |
| PRODUCT_DIM | MARGIN_PCT missing % symbol | INVALID_FORMAT | WARNING |
| PRODUCT_DIM | Negative UNIT_COST/UNIT_PRICE | NEGATIVE_VALUE | WARNING |
| TIME_DIM | NULL DATE_KEY | NULL_CHECK | CRITICAL |
| TIME_DIM | Duplicate DATE_KEY | DUPLICATE_KEY | CRITICAL |
| TIME_DIM | FULL_DATE unparseable | INVALID_FORMAT | WARNING |
| LOCATION_DIM | NULL LOCATION_KEY | NULL_CHECK | CRITICAL |
| LOCATION_DIM | Duplicate LOCATION_KEY | DUPLICATE_KEY | CRITICAL |
| LOCATION_DIM | LAT/LON out of range | RANGE_CHECK | WARNING |

---

## DQ Checks: SP_SILVER_TO_GOLD (7 checks + 1 post-load sanity)

| Table | Check | Type | Severity |
|---|---|---|---|
| SILVER.SALES_FACT | NULL CHANNEL or ORDER_STATUS | NULL_CHECK | WARNING |
| SILVER.SALES_FACT | NULL foreign keys | NULL_CHECK | CRITICAL |
| SILVER.SALES_FACT | Negative NET_AMOUNT | NEGATIVE_VALUE | WARNING |
| SILVER.CUSTOMER_DIM | NULL SEGMENT or LOYALTY_TIER | NULL_CHECK | WARNING |
| SILVER.PRODUCT_DIM | NULL CATEGORY or BRAND | NULL_CHECK | WARNING |
| SILVER.PRODUCT_DIM | NULL MARGIN_PCT_NUM | NULL_CHECK | WARNING |
| SILVER.LOCATION_DIM | NULL REGION or STORE_TYPE | NULL_CHECK | WARNING |
| GOLD.SALES_BY_CHANNEL | Revenue mismatch vs SILVER | RANGE_CHECK | CRITICAL |

---

## How to Run

```sql
-- Run full pipeline
CALL SALES_DW.BRONZE.SP_BRONZE_TO_SILVER();
CALL SALES_DW.SILVER.SP_SILVER_TO_GOLD();

-- Monitor runs
SELECT * FROM SALES_DW.AUDIT.PROC_EXECUTION_LOG ORDER BY CREATED_AT DESC;

-- Check DQ issues
SELECT * FROM SALES_DW.AUDIT.DQ_ISSUE_LOG ORDER BY CREATED_AT DESC;

-- Check errors
SELECT * FROM SALES_DW.AUDIT.ERROR_LOG ORDER BY CREATED_AT DESC;
```

---

## Where to See the Code in Snowsight

1. Snowsight -> Data -> SALES_DW -> BRONZE -> Procedures -> SP_BRONZE_TO_SILVER
2. Snowsight -> Data -> SALES_DW -> SILVER -> Procedures -> SP_SILVER_TO_GOLD
Or run: SELECT GET_DDL('PROCEDURE', 'SALES_DW.BRONZE.SP_BRONZE_TO_SILVER()');

---

## Test Run Results (2026-05-15)

| Execution ID | Procedure | Status | Runtime (s) | Rows | DQ Issues | Errors |
|---|---|---|---|---|---|---|
| 1 | SP_BRONZE_TO_SILVER | SUCCESS | 9.589 | 70 | 0 | 0 |
| 101 | SP_SILVER_TO_GOLD | SUCCESS | 6.622 | 28 | 0 | 0 |
