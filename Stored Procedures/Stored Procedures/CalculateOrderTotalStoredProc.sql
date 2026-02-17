CREATE OR REPLACE PROCEDURE CalculateOrderTotalStoredProc(
    p_order_id integer,
    OUT p_total_amount decimal(10,2)
)
AS $$
BEGIN
    SELECT SUM(quantity * unit_price) INTO p_total_amount
    FROM order_item
    WHERE order_id = p_order_id;
END;
$$ LANGUAGE plpgsql;
