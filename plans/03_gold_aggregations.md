# Plan 03 - GOLD Layer Aggregations (Medallion Architecture)

**Date:** 2026-05-15
**Database:** SALES_DW
**Layer:** GOLD - Aggregated, Business-Ready Marts

---

## Overview

Build 4 pre-aggregated KPI mart tables in GOLD by joining SILVER.SALES_FACT
with all 4 dimension tables. Each mart answers a different business question
and includes a consistent set of KPI measures plus audit columns.

---

## Architecture

```
SALES_DW
  +-- BRONZE   Raw ingestion zone
  +-- SILVER   Cleansed and conformed data
  +-- GOLD     Aggregated, business-ready marts  (this plan)
        +-- SALES_BY_CHANNEL           channel + monthly trends
        +-- SALES_BY_PRODUCT           category + brand profitability
        +-- SALES_BY_REGION            geographic performance
        +-- SALES_BY_CUSTOMER_SEGMENT  customer value by loyalty
```

---

## Shared KPI Measures (all 4 marts)

| Measure              | Formula                                          |
|----------------------|--------------------------------------------------|
| TOTAL_ORDERS         | COUNT(DISTINCT SALES_ID)                         |
| TOTAL_QUANTITY       | SUM(QUANTITY)                                    |
| TOTAL_GROSS_AMOUNT   | ROUND(SUM(GROSS_AMOUNT), 2)                      |
| TOTAL_DISCOUNT_AMOUNT| ROUND(SUM(DISCOUNT_AMOUNT), 2)                   |
| TOTAL_NET_REVENUE    | ROUND(SUM(NET_AMOUNT), 2)                        |
| TOTAL_COST           | ROUND(SUM(COST_AMOUNT), 2)                       |
| TOTAL_GROSS_PROFIT   | ROUND(SUM(GROSS_PROFIT), 2)                      |
| AVG_PROFIT_MARGIN_PCT| ROUND(AVG(PROFIT_MARGIN_PCT), 2)                 |
| _LOADED_AT           | CURRENT_TIMESTAMP()                              |
| _SOURCE              | 'SILVER.SALES_FACT+<dim_table>'                  |

---

## Step 1 - GOLD.SALES_BY_CHANNEL

**Grain:** Year + Quarter + Month + Channel
**Join:** SILVER.SALES_FACT + SILVER.TIME_DIM on DATE_KEY
**Group by:** YEAR, QUARTER, MONTH_NUM, MONTH_NAME, CHANNEL
**Use case:** Channel performance over time (Online vs In-Store vs Partner)

Channels in data: Online, In-Store, Partner

---

## Step 2 - GOLD.SALES_BY_PRODUCT

**Grain:** Category + Sub-Category + Brand
**Join:** SILVER.SALES_FACT + SILVER.PRODUCT_DIM on PRODUCT_KEY
**Group by:** CATEGORY, SUB_CATEGORY, BRAND
**Use case:** Product category profitability (which categories/brands drive profit)

Categories in data: Electronics, Furniture, Kitchen, Stationery

---

## Step 3 - GOLD.SALES_BY_REGION

**Grain:** Region + Store Type
**Join:** SILVER.SALES_FACT + SILVER.LOCATION_DIM on LOCATION_KEY
**Group by:** REGION, STORE_TYPE
**Use case:** Geographic performance (which regions and store formats drive revenue)

Regions in data: Northeast, West, Southeast, Midwest, Mountain, Northwest, South, Southwest

---

## Step 4 - GOLD.SALES_BY_CUSTOMER_SEGMENT

**Grain:** Customer Segment + Loyalty Tier
**Join:** SILVER.SALES_FACT + SILVER.CUSTOMER_DIM on CUSTOMER_KEY
**Group by:** SEGMENT, LOYALTY_TIER
**Use case:** Customer value analysis by loyalty tier (Bronze to Platinum)

---

## Verification

```sql
-- Row counts
SELECT 'SALES_BY_CHANNEL'          AS tbl, COUNT(*) FROM SALES_DW.GOLD.SALES_BY_CHANNEL          UNION ALL
SELECT 'SALES_BY_PRODUCT'          AS tbl, COUNT(*) FROM SALES_DW.GOLD.SALES_BY_PRODUCT          UNION ALL
SELECT 'SALES_BY_REGION'           AS tbl, COUNT(*) FROM SALES_DW.GOLD.SALES_BY_REGION           UNION ALL
SELECT 'SALES_BY_CUSTOMER_SEGMENT' AS tbl, COUNT(*) FROM SALES_DW.GOLD.SALES_BY_CUSTOMER_SEGMENT;

-- Revenue sanity check: GOLD total must match SILVER total
SELECT SUM(TOTAL_NET_REVENUE) FROM SALES_DW.GOLD.SALES_BY_CHANNEL;
SELECT SUM(NET_AMOUNT)        FROM SALES_DW.SILVER.SALES_FACT;
```

---

## Row Counts After Execution

| Mart                        | Rows |
|-----------------------------|------|
| GOLD.SALES_BY_CHANNEL       | TBD  |
| GOLD.SALES_BY_PRODUCT       | TBD  |
| GOLD.SALES_BY_REGION        | TBD  |
| GOLD.SALES_BY_CUSTOMER_SEGMENT | TBD |

---

## Next Steps

- Connect a BI tool (e.g. Tableau, Power BI, Streamlit) to GOLD marts
- Add Dynamic Tables for automated BRONZE -> SILVER -> GOLD refresh
- Build a Cortex Analyst semantic view on top of GOLD for natural language queries
