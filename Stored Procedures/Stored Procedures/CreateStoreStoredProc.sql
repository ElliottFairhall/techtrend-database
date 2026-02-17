CREATE OR REPLACE PROCEDURE CreateStoreStoredProc(
    p_name varchar(255),
    p_manager_name varchar(255),
    p_opening_hours time,
    p_closing_hours time,
    p_geography_id integer
)
AS $$
BEGIN
    INSERT INTO store (name, manager_name, opening_hours, closing_hours, geography_id, created_on)
    VALUES (p_name, p_manager_name, p_opening_hours, p_closing_hours, p_geography_id, NOW());
END;
$$ LANGUAGE plpgsql;
