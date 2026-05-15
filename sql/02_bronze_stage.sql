-- =============================================================================
-- 02_bronze_stage.sql
-- Creates the internal stage used to load raw CSV files into BRONZE
-- =============================================================================

USE SCHEMA SALES_DW.BRONZE;

CREATE OR REPLACE STAGE SALES_DW.BRONZE.RAW_STAGE
    FILE_FORMAT = (
        TYPE                         = 'CSV'
        FIELD_OPTIONALLY_ENCLOSED_BY = '"'
        SKIP_HEADER                  = 1
        NULL_IF                      = ('', 'NULL')
        EMPTY_FIELD_AS_NULL          = TRUE
    )
    COMMENT = 'Internal stage for raw CSV ingestion into BRONZE layer';

-- ── Upload files (run from SnowSQL or Cortex CLI) ────────────────────────────
-- PUT file:///path/to/SALES_FACT.csv    @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;
-- PUT file:///path/to/CUSTOMER_DIM.csv  @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;
-- PUT file:///path/to/TIME_DIM.csv      @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;
-- PUT file:///path/to/PRODUCT_DIM.csv   @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;
-- PUT file:///path/to/LOCATION_DIM.csv  @SALES_DW.BRONZE.RAW_STAGE AUTO_COMPRESS=TRUE OVERWRITE=TRUE;

-- ── Load tables from stage ───────────────────────────────────────────────────
-- COPY INTO SALES_DW.BRONZE.<TABLE>
--   FROM @SALES_DW.BRONZE.RAW_STAGE/<file>.csv.gz
--   FILE_FORMAT = (TYPE='CSV' SKIP_HEADER=1 EMPTY_FIELD_AS_NULL=TRUE)
--   ON_ERROR = 'ABORT_STATEMENT';
