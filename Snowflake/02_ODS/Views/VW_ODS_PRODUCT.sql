-- =================================================================
-- VIEW: TECHTREND_DB.ODS.VW_ODS_PRODUCT
-- DESCRIPTION: Deduplicates staging stream data for ODS merge.
-- =================================================================
CREATE OR REPLACE VIEW TECHTREND_DB.ODS.VW_ODS_PRODUCT AS
SELECT *
FROM TECHTREND_DB.STAGING.STRM_STG_PRODUCT
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY PRODUCT_ID
    ORDER BY CREATED_ON DESC, METADATA$TS DESC
) = 1
COMMENT = 'Deduplicated view of product stream changes';
