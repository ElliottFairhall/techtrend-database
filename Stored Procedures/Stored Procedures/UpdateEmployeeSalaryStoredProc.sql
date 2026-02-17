CREATE OR REPLACE PROCEDURE UpdateEmployeeSalaryStoredProc(
    p_employee_id integer,
    p_new_salary decimal(10,2)
)
AS $$
BEGIN
    UPDATE employee
    SET salary = p_new_salary,
        updated_on = NOW()
    WHERE employee_id = p_employee_id;
END;
$$ LANGUAGE plpgsql;
