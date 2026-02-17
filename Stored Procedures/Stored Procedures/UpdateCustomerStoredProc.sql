CREATE OR REPLACE PROCEDURE UpdateCustomerStoredProc(
    p_customer_id integer,
    p_name varchar(255),
    p_email varchar(255),
    p_phone varchar(255),
    p_address_street varchar(255),
    p_address_city varchar(255),
    p_address_county varchar(255),
    p_address_postcode varchar(255)
)
AS $$
BEGIN
    UPDATE customer
    SET name = p_name,
        email = p_email,
        phone = p_phone,
        address_street = p_address_street,
        address_city = p_address_city,
        address_county = p_address_county,
        address_postcode = p_address_postcode,
        created_on = NOW()
    WHERE customer_id = p_customer_id;
END;
$$ LANGUAGE plpgsql;
