CREATE OR REPLACE PROCEDURE DeleteProductStoredProc(
    p_product_id integer
)
AS $$
BEGIN
    DELETE FROM product
    WHERE product_id = p_product_id;
END;
$$ LANGUAGE plpgsql;
