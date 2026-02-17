CREATE OR REPLACE VIEW StaffPerformanceView AS
SELECT
    S.Staff_Id,
    CONCAT(S.Staff_First_Name, ' ', S.Staff_Last_Name) AS Staff_Name,
    SUM(Pi.Quantity * Pi.Unit_Price) AS Total_Sales_Amount,
    SUM(Pi.Quantity * Pi.Unit_Price) / EXTRACT(HOUR FROM (MAX(T.Clock_Out) - MIN(T.Clock_In))) AS Average_Sales_Per_Hour
FROM
    Staff AS S
INNER JOIN
    Timesheet AS T ON S.Staff_Id = T.Staff_Id
INNER JOIN
    Purchase_Item AS Pi ON T.Purchase_Id = Pi.Purchase_Id
GROUP BY
    S.Staff_Id, Staff_Name;
