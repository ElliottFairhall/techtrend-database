CREATE OR REPLACE PROCEDURE GetStoreRevenueStoredProc(
    p_store_id integer,
    p_start_date date,
    p_end_date date,
    OUT p_revenue decimal(10,2)
)
AS $$
BEGIN
    SELECT SUM(total_amount) INTO p_revenue
    FROM purchase
    WHERE store_id = p_store_id
    AND date BETWEEN p_start_date AND p_end_date;
END;
$$ LANGUAGE plpgsql;
