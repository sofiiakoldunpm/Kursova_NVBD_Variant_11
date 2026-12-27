/* Відпустки й лікарняні. Час роботи ділиться на блоки по 180 днів:
   на початку блока можливий лікарняний, у середині – відпустка, тому періоди не перетинаються. */
USE Kursova_Payroll;
GO
SET NOCOUNT ON;
;WITH b AS (
    SELECT e.EmployeeID, ISNULL(e.DismissalDate, '2026-11-30') AS LastDate, k.k, st.d AS BlockStart,
           HASHBYTES('MD5', CONCAT('vac', e.EmployeeID, '|', k.k)) AS h
    FROM dbo.Employees e
    CROSS JOIN (SELECT TOP (23) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS k FROM sys.all_columns) k
    CROSS APPLY (SELECT DATEADD(DAY, 180 * k.k, IIF(e.HireDate < '2016-01-01', CAST('2016-01-01' AS date), e.HireDate)) AS d) st
), r AS (
    SELECT *, CAST(SUBSTRING(h,1,2) AS int) r1, CAST(SUBSTRING(h,3,2) AS int) r2, CAST(SUBSTRING(h,5,2) AS int) r3,
              CAST(SUBSTRING(h,7,2) AS int) r4, CAST(SUBSTRING(h,9,2) AS int) r5, CAST(SUBSTRING(h,11,2) AS int) r6
    FROM b
), v AS (
    SELECT EmployeeID, LastDate, 2 AS TypeID, DATEADD(DAY, 5 + r2 % 41, BlockStart) AS s, 5 + r3 % 6 AS len
    FROM r WHERE r1 % 100 < 70
    UNION ALL
    SELECT EmployeeID, LastDate, t.TypeID, DATEADD(DAY, 60 + r5 % 91, BlockStart), CASE t.TypeID WHEN 3 THEN 3 + r6 % 3 WHEN 4 THEN 10 + r6 % 5 ELSE 12 + r6 % 3 END
    FROM r CROSS APPLY (SELECT CASE WHEN r4 % 100 < 85 THEN 1 WHEN r4 % 100 < 93 THEN 3 ELSE 4 END AS TypeID) t
    WHERE k > 0                       -- перша відпустка – після шести місяців роботи
)
INSERT dbo.Vacations (EmployeeID, VacationTypeID, StartDate, EndDate)
SELECT EmployeeID, TypeID, s, DATEADD(DAY, len - 1, s)
FROM v WHERE DATEADD(DAY, len - 1, s) <= LastDate
ORDER BY s, EmployeeID;
PRINT CONCAT('Vacations: ', @@ROWCOUNT);
GO
