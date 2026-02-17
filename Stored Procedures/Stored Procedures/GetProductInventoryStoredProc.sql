CREATE OR REPLACE PROCEDURE GetProductInventoryStoredProc(
    p_product_id integer,
    OUT p_inventory_quantity integer
)
AS $$
BEGIN
    SELECT stock_level INTO p_inventory_quantity
    FROM product
    WHERE product_id = p_product_id;
END;
$$ LANGUAGE plpgsql;
