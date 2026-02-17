CREATE OR REPLACE PROCEDURE ClockInStoredProc(
    p_staff_id integer,
    p_pay_rate decimal(10,2)
)
AS $$
BEGIN
    INSERT INTO timesheet (staff_id, clock_in, pay_rate, created_on)
    VALUES (p_staff_id, NOW(), p_pay_rate, NOW());
END;
$$ LANGUAGE plpgsql;
