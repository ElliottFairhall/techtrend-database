CREATE OR REPLACE VIEW ProductSalesView AS
SELECT
    P.Product_Id,
    P.Name AS Product_Name,
    P.Category,
    SUM(Pi.Quantity) AS Total_Sales
FROM
    Product AS P
INNER JOIN
    Purchase_Item AS Pi ON P.Product_Id = Pi.Product_Id
GROUP BY
    P.Product_Id, P.Name, P.Category;
