/* Верифікація: обсяги та бізнес-правила. Усі лічильники порушень мають дорівнювати 0. */
USE Kursova_Payroll;
GO
SET NOCOUNT ON;
SELECT t.name AS TableName, SUM(p.rows) AS RowsCount
FROM sys.tables t JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0,1)
WHERE t.schema_id = SCHEMA_ID('dbo') GROUP BY t.name ORDER BY 2 DESC;

SELECT 'Довідникові дані разом' AS Metric, (SELECT COUNT(*) FROM dbo.Employees) + (SELECT COUNT(*) FROM dbo.EmployeePositionHistory)
     + (SELECT COUNT(*) FROM dbo.Vacations) + (SELECT COUNT(*) FROM dbo.WorkCalendar) + 20 + 22 AS Value;

SELECT 'Табель поза періодом роботи' AS Rule_, COUNT(*) AS Violations FROM dbo.WorkTime w JOIN dbo.Employees e ON e.EmployeeID = w.EmployeeID WHERE w.WorkDate < e.HireDate OR w.WorkDate > e.DismissalDate
UNION ALL SELECT 'Табель під час відпустки', COUNT(*) FROM dbo.Vacations v JOIN dbo.WorkTime w ON w.EmployeeID = v.EmployeeID AND w.WorkDate BETWEEN v.StartDate AND v.EndDate
UNION ALL SELECT 'Табель у вихідні та свята', COUNT(*) FROM dbo.WorkTime w JOIN dbo.WorkCalendar c ON c.CalendarDate = w.WorkDate WHERE c.IsWorkingDay = 0
UNION ALL SELECT 'Перетин відпусток', COUNT(*) FROM (SELECT StartDate, LAG(EndDate) OVER (PARTITION BY EmployeeID ORDER BY StartDate) pe FROM dbo.Vacations) x WHERE pe >= StartDate
UNION ALL SELECT 'Розриви або перетини історії посад', COUNT(*) FROM (SELECT StartDate, LAG(EndDate) OVER (PARTITION BY EmployeeID ORDER BY StartDate) pe, ROW_NUMBER() OVER (PARTITION BY EmployeeID ORDER BY StartDate) k FROM dbo.EmployeePositionHistory) x WHERE k > 1 AND (pe IS NULL OR DATEADD(DAY, 1, pe) <> StartDate)
UNION ALL SELECT 'Посада не збігається з останнім записом історії', COUNT(*) FROM dbo.Employees e CROSS APPLY (SELECT TOP (1) * FROM dbo.EmployeePositionHistory h WHERE h.EmployeeID = e.EmployeeID ORDER BY StartDate DESC) h WHERE h.PositionID <> e.PositionID OR h.DepartmentID <> e.DepartmentID OR ISNULL(h.EndDate, '9999-12-31') <> ISNULL(e.DismissalDate, '9999-12-31')
UNION ALL SELECT 'Виплата раніше за дату прийняття', COUNT(*) FROM dbo.Payments p JOIN dbo.Employees e ON e.EmployeeID = p.EmployeeID WHERE p.PaymentDate < e.HireDate
UNION ALL SELECT 'Виплачено більше, ніж належить', COUNT(*) FROM
    (SELECT EmployeeID, PayPeriod, SUM(s) s FROM (SELECT EmployeeID, PayPeriod, SUM(Amount) s FROM dbo.Accruals GROUP BY EmployeeID, PayPeriod
        UNION ALL SELECT EmployeeID, PayPeriod, -SUM(Amount) FROM dbo.Deductions GROUP BY EmployeeID, PayPeriod
        UNION ALL SELECT EmployeeID, PayPeriod, -SUM(Amount) FROM dbo.Payments GROUP BY EmployeeID, PayPeriod) q GROUP BY EmployeeID, PayPeriod) z WHERE s < 0;

SELECT YEAR(a.PayPeriod) AS Year_, COUNT(DISTINCT a.EmployeeID) AS Employees, SUM(a.Amount) AS Accrued, SUM(a.Amount) / COUNT(DISTINCT CONCAT(a.EmployeeID, '|', MONTH(a.PayPeriod))) AS AvgMonthly
FROM dbo.Accruals a GROUP BY YEAR(a.PayPeriod) ORDER BY 1;

SELECT (SELECT SUM(Amount) FROM dbo.Accruals) AS Accrued, (SELECT SUM(Amount) FROM dbo.Deductions) AS Deducted, (SELECT SUM(Amount) FROM dbo.Payments) AS Paid,
       (SELECT SUM(Amount) FROM dbo.Accruals) - (SELECT SUM(Amount) FROM dbo.Deductions) - (SELECT SUM(Amount) FROM dbo.Payments) AS Debt;

SELECT d.DepartmentName, COUNT(*) AS ActiveEmployees FROM dbo.Employees e JOIN dbo.Departments d ON d.DepartmentID = e.DepartmentID WHERE e.DismissalDate IS NULL GROUP BY d.DepartmentName ORDER BY 2 DESC;
GO
DROP TABLE IF EXISTS gen.Dept; DROP TABLE IF EXISTS gen.Pos; DROP SCHEMA IF EXISTS gen;
GO
