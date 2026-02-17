-- =============================================================================
-- PROCEDURE: TECHTREND_DB.DOMAIN.PRC_LOAD_FCT_LOYALTY
-- =============================================================================
-- Purpose:    Load FCT_LOYALTY fact table with loyalty points transactions
-- Layer:      03_DOMAIN (Dimensional Model)
-- Pattern:    Transaction Fact Load (Points Earned/Redeemed)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- =============================================================================

CREATE OR REPLACE PROCEDURE TECHTREND_DB.DOMAIN.PRC_LOAD_FCT_LOYALTY()
RETURNS STRING
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
    v_rows_inserted INTEGER DEFAULT 0;
    v_start_ts TIMESTAMP_NTZ;
BEGIN
    v_start_ts := CURRENT_TIMESTAMP();

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Started FCT_LOYALTY load',
        'PRC_LOAD_FCT_LOYALTY'
    );

    INSERT INTO TECHTREND_DB.DOMAIN.FCT_LOYALTY (
        CUSTOMER_KEY,
        STORE_KEY,
        TRANSACTION_DATE_KEY,
        LOYALTY_PROGRAM_ID,
        TRANSACTION_TYPE,
        POINTS_AMOUNT,
        POINTS_BALANCE,
        DW_INSERT_TS
    )
    SELECT
        dc.CUSTOMER_KEY,
        ds.STORE_KEY,
        dd.DATE_KEY AS TRANSACTION_DATE_KEY,
        lp.LOYALTY_PROGRAM_ID,
        lp.TRANSACTION_TYPE,
        lp.POINTS_AMOUNT,
        lp.POINTS_BALANCE,
        CURRENT_TIMESTAMP() AS DW_INSERT_TS
    FROM TECHTREND_DB.ODS.ODS_LOYALTY_PROGRAM lp
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_CUSTOMER dc
        ON lp.CUSTOMER_ID = dc.CUSTOMER_ID
       AND lp.TRANSACTION_DATE >= dc.EFFECTIVE_FROM
       AND (lp.TRANSACTION_DATE < dc.EFFECTIVE_TO OR dc.EFFECTIVE_TO IS NULL)
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_STORE ds
        ON lp.STORE_ID = ds.STORE_ID
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_DATE dd
        ON dd.FULL_DATE = lp.TRANSACTION_DATE
    WHERE NOT EXISTS (
        SELECT 1
        FROM TECHTREND_DB.DOMAIN.FCT_LOYALTY fl
        WHERE fl.LOYALTY_PROGRAM_ID = lp.LOYALTY_PROGRAM_ID
    );

    v_rows_inserted := SQLROWCOUNT;

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Completed FCT_LOYALTY load. Rows: ' || v_rows_inserted,
        'PRC_LOAD_FCT_LOYALTY'
    );

    RETURN 'SUCCESS: Loaded ' || v_rows_inserted || ' loyalty transactions';

EXCEPTION
    WHEN OTHER THEN
        CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
            'ERROR',
            'Failed FCT_LOYALTY load: ' || SQLERRM,
            'PRC_LOAD_FCT_LOYALTY'
        );
        RETURN 'ERROR: ' || SQLERRM;
END;
$$;
