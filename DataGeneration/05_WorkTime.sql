/* Табель: щоденні записи за робочими днями 01.01.2016–30.11.2026, порціями по роках. */
USE Kursova_Payroll;
GO
SET NOCOUNT ON;
DECLARE @y int = 2016, @rows int;
WHILE @y <= 2026
BEGIN
    INSERT dbo.WorkTime WITH (TABLOCK) (EmployeeID, WorkDate, HoursWorked, HoursOvertime)
    SELECT e.EmployeeID, c.CalendarDate,
           CASE WHEN r1 % 100 < 94 THEN 8 ELSE 4 + r2 % 4 END,
           CASE WHEN r1 % 100 < 94 AND r3 % 1000 < IIF(d.DepartmentType = N'Виробництво', 100, 20) THEN 1 + r4 % 3 ELSE 0 END
    FROM dbo.WorkCalendar c
    JOIN dbo.Employees e   ON c.CalendarDate >= e.HireDate AND c.CalendarDate <= ISNULL(e.DismissalDate, '2026-11-30')
    JOIN dbo.Departments d ON d.DepartmentID = e.DepartmentID
    CROSS APPLY (SELECT HASHBYTES('MD5', CONCAT(e.EmployeeID, '|', DATEDIFF(DAY, 0, c.CalendarDate))) h) z
    CROSS APPLY (SELECT CAST(SUBSTRING(h,1,2) AS int) r1, CAST(SUBSTRING(h,3,2) AS int) r2, CAST(SUBSTRING(h,5,2) AS int) r3,
                        CAST(SUBSTRING(h,7,2) AS int) r4, CAST(SUBSTRING(h,9,2) AS int) r5) r
    WHERE c.IsWorkingDay = 1
      AND c.CalendarDate BETWEEN DATEFROMPARTS(@y, 1, 1) AND IIF(@y = 2026, CAST('2026-11-30' AS date), DATEFROMPARTS(@y, 12, 31))
      AND r5 % 100 <> 0                    -- близько 1 % неявок
      AND NOT EXISTS (SELECT 1 FROM dbo.Vacations v WHERE v.EmployeeID = e.EmployeeID AND c.CalendarDate BETWEEN v.StartDate AND v.EndDate)
    ORDER BY c.CalendarDate, e.EmployeeID;
    SET @rows = @@ROWCOUNT;
    RAISERROR('WorkTime %d: %d', 0, 1, @y, @rows) WITH NOWAIT;
    SET @y += 1;
END;
GO
