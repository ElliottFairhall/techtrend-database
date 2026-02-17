CREATE OR REPLACE PROCEDURE ProcessPurchaseStoredProc(
    p_date date,
    p_total_amount decimal(10,2),
    p_discount_amount decimal(10,2),
    p_VAT_amount decimal(10,2),
    p_payment_method varchar(255),
    p_online_order_flag boolean,
    p_customer_id integer,
    p_store_id integer,
    p_product_id integer,
    p_quantity integer,
    p_unit_price decimal(10,2)
)
AS $$
DECLARE
    v_purchase_id INTEGER;
BEGIN
    -- Insert into purchase table
    INSERT INTO purchase (date, total_amount, discount_amount, VAT_amount, payment_method, online_order_flag, customer_id, store_id, created_on)
    VALUES (p_date, p_total_amount, p_discount_amount, p_VAT_amount, p_payment_method, p_online_order_flag, p_customer_id, p_store_id, NOW())
    RETURNING purchase_id INTO v_purchase_id;

    -- Insert into purchase_item table
    INSERT INTO purchase_item (purchase_id, product_id, quantity, unit_price, created_on)
    VALUES (v_purchase_id, p_product_id, p_quantity, p_unit_price, NOW());
END;
$$ LANGUAGE plpgsql;
