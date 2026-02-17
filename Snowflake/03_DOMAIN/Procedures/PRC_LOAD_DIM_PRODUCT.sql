-- =============================================================================
-- PROCEDURE: TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_PRODUCT
-- =============================================================================
-- Purpose:    Load DIM_PRODUCT dimension with SCD Type 2 history tracking
-- Layer:      03_DOMAIN (Dimensional Model)
-- Pattern:    Slowly Changing Dimension Type 2 (Price and Attribute History)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- Modified:   2026-02-16
-- =============================================================================
-- SCD Type 2 Methodology:
--   Track price changes, category reclassifications, and warranty changes
--   Each change creates new version with new PRODUCT_KEY (surrogate key)
-- =============================================================================
-- Tracked Attributes (Changes Trigger New Version):
--   Pricing:
--     - CURRENT_PRICE (price changes create history for margin analysis)
--     - COST_PRICE (for historical margin calculations)
--   Classification:
--     - CATEGORY, SUBCATEGORY (product reclassifications)
--   Warranty:
--     - WARRANTY_MONTHS (warranty period changes)
-- =============================================================================
-- Non-Tracked Attributes (SCD Type 1 - Overwrite):
--   - PRODUCT_NAME (minor name updates don't warrant new version)
--   - DESCRIPTION (descriptive text updates)
--   - IN_STOCK (real-time inventory flag)
-- =============================================================================
-- Dependencies:
--   Upstream:   TECHTREND_DB.ODS.ODS_PRODUCT
--   Downstream: TECHTREND_DB.DOMAIN.FCT_SALES (uses PRODUCT_KEY)
--               TECHTREND_DB.DOMAIN.FCT_INVENTORY_SNAPSHOT (uses PRODUCT_KEY)
-- =============================================================================

CREATE OR REPLACE PROCEDURE TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_PRODUCT()
RETURNS STRING
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
    v_rows_inserted INTEGER DEFAULT 0;
    v_rows_updated INTEGER DEFAULT 0;
    v_rows_expired INTEGER DEFAULT 0;
    v_start_ts TIMESTAMP_NTZ;
    v_end_ts TIMESTAMP_NTZ;
BEGIN
    v_start_ts := CURRENT_TIMESTAMP();

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Started DIM_PRODUCT SCD Type 2 load',
        'PRC_LOAD_DIM_PRODUCT'
    );

    -- ==========================================================================
    -- STEP 1: EXPIRE CHANGED PRODUCTS (SCD Type 2)
    -- ==========================================================================
    UPDATE TECHTREND_DB.DOMAIN.DIM_PRODUCT tgt
    SET
        EFFECTIVE_TO = CURRENT_TIMESTAMP(),
        IS_CURRENT = FALSE,
        DW_UPDATE_TS = CURRENT_TIMESTAMP()
    WHERE tgt.IS_CURRENT = TRUE
      AND tgt.PRODUCT_ID IN (
          SELECT src.PRODUCT_ID
          FROM TECHTREND_DB.ODS.ODS_PRODUCT src
          JOIN TECHTREND_DB.DOMAIN.DIM_PRODUCT dim
            ON src.PRODUCT_ID = dim.PRODUCT_ID
           AND dim.IS_CURRENT = TRUE
          WHERE src.MD5_HASH <> dim.MD5_HASH
      );

    v_rows_expired := SQLROWCOUNT;

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Expired ' || v_rows_expired || ' changed product versions',
        'PRC_LOAD_DIM_PRODUCT'
    );

    -- ==========================================================================
    -- STEP 2: INSERT NEW VERSIONS FOR CHANGED PRODUCTS
    -- ==========================================================================
    INSERT INTO TECHTREND_DB.DOMAIN.DIM_PRODUCT (
        PRODUCT_ID,
        PRODUCT_NAME,
        SKU,
        CATEGORY,
        SUBCATEGORY,
        BRAND,
        DESCRIPTION,
        CURRENT_PRICE,
        COST_PRICE,
        CURRENCY,
        WARRANTY_MONTHS,
        IS_ACTIVE,
        EFFECTIVE_FROM,
        EFFECTIVE_TO,
        IS_CURRENT,
        SOURCE_SYSTEM,
        MD5_HASH,
        DW_INSERT_TS,
        DW_UPDATE_TS
    )
    SELECT
        src.PRODUCT_ID,
        src.PRODUCT_NAME,
        src.SKU,
        src.CATEGORY,
        src.SUBCATEGORY,
        src.BRAND,
        src.DESCRIPTION,
        src.PRICE,
        src.COST,
        'GBP' AS CURRENCY,
        src.WARRANTY_MONTHS,
        TRUE AS IS_ACTIVE,
        CURRENT_TIMESTAMP() AS EFFECTIVE_FROM,
        NULL AS EFFECTIVE_TO,
        TRUE AS IS_CURRENT,
        'TECHTREND_OLTP' AS SOURCE_SYSTEM,
        src.MD5_HASH,
        CURRENT_TIMESTAMP() AS DW_INSERT_TS,
        CURRENT_TIMESTAMP() AS DW_UPDATE_TS
    FROM TECHTREND_DB.ODS.ODS_PRODUCT src
    WHERE src.PRODUCT_ID IN (
        SELECT PRODUCT_ID
        FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT
        WHERE EFFECTIVE_TO IS NOT NULL
          AND EFFECTIVE_TO >= v_start_ts
    );

    v_rows_updated := SQLROWCOUNT;

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Inserted ' || v_rows_updated || ' new versions for changed products',
        'PRC_LOAD_DIM_PRODUCT'
    );

    -- ==========================================================================
    -- STEP 3: INSERT BRAND NEW PRODUCTS
    -- ==========================================================================
    INSERT INTO TECHTREND_DB.DOMAIN.DIM_PRODUCT (
        PRODUCT_ID,
        PRODUCT_NAME,
        SKU,
        CATEGORY,
        SUBCATEGORY,
        BRAND,
        DESCRIPTION,
        CURRENT_PRICE,
        COST_PRICE,
        CURRENCY,
        WARRANTY_MONTHS,
        IS_ACTIVE,
        EFFECTIVE_FROM,
        EFFECTIVE_TO,
        IS_CURRENT,
        SOURCE_SYSTEM,
        MD5_HASH,
        DW_INSERT_TS,
        DW_UPDATE_TS
    )
    SELECT
        src.PRODUCT_ID,
        src.PRODUCT_NAME,
        src.SKU,
        src.CATEGORY,
        src.SUBCATEGORY,
        src.BRAND,
        src.DESCRIPTION,
        src.PRICE,
        src.COST,
        'GBP' AS CURRENCY,
        src.WARRANTY_MONTHS,
        TRUE AS IS_ACTIVE,
        CURRENT_TIMESTAMP() AS EFFECTIVE_FROM,
        NULL AS EFFECTIVE_TO,
        TRUE AS IS_CURRENT,
        'TECHTREND_OLTP' AS SOURCE_SYSTEM,
        src.MD5_HASH,
        CURRENT_TIMESTAMP() AS DW_INSERT_TS,
        CURRENT_TIMESTAMP() AS DW_UPDATE_TS
    FROM TECHTREND_DB.ODS.ODS_PRODUCT src
    WHERE NOT EXISTS (
        SELECT 1
        FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT dim
        WHERE dim.PRODUCT_ID = src.PRODUCT_ID
    );

    v_rows_inserted := SQLROWCOUNT;

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Inserted ' || v_rows_inserted || ' brand new products',
        'PRC_LOAD_DIM_PRODUCT'
    );

    -- ==========================================================================
    -- COMPLETION
    -- ==========================================================================
    v_end_ts := CURRENT_TIMESTAMP();

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Completed DIM_PRODUCT load. New: ' || v_rows_inserted ||
        ', Changed: ' || v_rows_updated ||
        ', Duration: ' || DATEDIFF('second', v_start_ts, v_end_ts) || 's',
        'PRC_LOAD_DIM_PRODUCT'
    );

    RETURN 'SUCCESS: Loaded ' || v_rows_inserted || ' new products, ' ||
           'updated ' || v_rows_updated || ' changed products';

EXCEPTION
    WHEN OTHER THEN
        CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
            'ERROR',
            'Failed DIM_PRODUCT load: ' || SQLERRM,
            'PRC_LOAD_DIM_PRODUCT'
        );
        RETURN 'ERROR: ' || SQLERRM;
END;
$$;

-- USAGE: CALL TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_PRODUCT();
