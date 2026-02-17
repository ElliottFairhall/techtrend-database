CREATE OR REPLACE VIEW CustomerPurchaseHistoryView AS
SELECT
    C.Customer_Id,
    C.Name AS Customer_Name,
    P.Date AS Purchase_Date,
    P.Total_Amount,
    P.Payment_Method
FROM
    Customer AS C
INNER JOIN
    Purchase AS P ON C.Customer_Id = P.Customer_Id;
