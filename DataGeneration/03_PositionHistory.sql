/* Історія посад: щорічний перегляд окладу 1 січня (~12 % на рік) і підвищення для чверті працівників. */
USE Kursova_Payroll;
GO
SET NOCOUNT ON;
;WITH seg AS (
    SELECT EmployeeID, HireDate AS StartDate FROM dbo.Employees
    UNION ALL
    SELECT e.EmployeeID, y.d
    FROM dbo.Employees e
    JOIN (SELECT CalendarDate d FROM dbo.WorkCalendar WHERE MONTH(CalendarDate) = 1 AND DAY(CalendarDate) = 1 AND YEAR(CalendarDate) BETWEEN 2016 AND 2026) y
      ON y.d > e.HireDate AND y.d <= ISNULL(e.DismissalDate, '2026-11-30')
), s AS (
    SELECT EmployeeID, StartDate,
           DATEADD(DAY, -1, LEAD(StartDate) OVER (PARTITION BY EmployeeID ORDER BY StartDate)) AS NextEnd,
           ROW_NUMBER() OVER (PARTITION BY EmployeeID ORDER BY StartDate) AS k,
           COUNT(*) OVER (PARTITION BY EmployeeID) AS cnt
    FROM seg
), x AS (
    SELECT s.*, e.DepartmentID, e.DismissalDate, g.Grp, e.PositionID AS FinalPos, gp.Ord,
           CAST(SUBSTRING(h.b, 1, 4) AS bigint) % 100 AS rPromo, CAST(SUBSTRING(h.b, 5, 4) AS bigint) AS rSeg,
           0.90 + CAST(SUBSTRING(h.b, 9, 4) AS bigint) % 26 / 100.0 AS Factor
    FROM s JOIN dbo.Employees e ON e.EmployeeID = s.EmployeeID
    JOIN dbo.Departments d ON d.DepartmentID = e.DepartmentID
    JOIN gen.Dept g ON g.DepartmentName = d.DepartmentName
    JOIN gen.Pos gp ON gp.Grp = g.Grp AND gp.PositionID = e.PositionID
    CROSS APPLY (SELECT HASHBYTES('MD5', CONCAT('hist', s.EmployeeID)) b) h
)
INSERT dbo.EmployeePositionHistory (EmployeeID, DepartmentID, PositionID, StartDate, EndDate, Salary)
SELECT x.EmployeeID, x.DepartmentID, p.PositionID, x.StartDate, ISNULL(x.NextEnd, x.DismissalDate),
       CAST(ROUND(p.BaseSalary * x.Factor * POWER(CAST(1.12 AS float), IIF(YEAR(x.StartDate) < 2015, 2015, YEAR(x.StartDate)) - 2026), -2) AS decimal(12,2))
FROM x
-- до «підвищення» працівник займав посаду на щабель нижче
LEFT JOIN gen.Pos low ON low.Grp = x.Grp AND low.Ord = x.Ord + 1
     AND x.cnt >= 2 AND x.rPromo < 25 AND x.k < 2 + x.rSeg % (x.cnt - IIF(x.cnt > 1, 1, 0))
JOIN dbo.Positions p ON p.PositionID = ISNULL(low.PositionID, x.FinalPos)
ORDER BY x.EmployeeID, x.StartDate;
PRINT CONCAT('History: ', @@ROWCOUNT);
GO
