CREATE OR REPLACE PROCEDURE AddProductStoredProc(
    p_name varchar(255),
    p_category varchar(255),
    p_stock_level integer,
    p_reorder_level integer,
    p_price decimal(10,2),
    p_cost_price decimal(10,2),
    p_warranty_period integer
)
AS $$
BEGIN
    INSERT INTO product (name, category, stock_level, reorder_level, price, cost_price, warranty_period, created_on)
    VALUES (p_name, p_category, p_stock_level, p_reorder_level, p_price, p_cost_price, p_warranty_period, NOW());
END;
$$ LANGUAGE plpgsql;
