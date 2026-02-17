CREATE OR REPLACE VIEW StorePerformanceView AS
SELECT
    S.Store_Id,
    S.Name AS Store_Name,
    SUM(P.Total_Amount) AS Total_Revenue,
    COUNT(P.Purchase_Id) AS Total_Purchases
FROM
    Store AS S
INNER JOIN
    Purchase AS P ON S.Store_Id = P.Store_Id
GROUP BY
    S.Store_Id, S.Name;
