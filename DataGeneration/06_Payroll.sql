/* Премії, розрахунок зарплати процедурою usp_CalculatePayroll та виплати за кожен місяць.
   Виплати: аванс 40 % до 20 числа, залишок до 7 числа наступного місяця.
   Борг виникає через затримки в окремих підрозділах і поодинокі невиплачені суми. */
USE Kursova_Payroll;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
DECLARE @p date = '2016-01-01', @today date = '2026-12-27', @adv date, @fin date, @end date;
WHILE @p <= '2026-11-01'
BEGIN
    SET @end = EOMONTH(@p);
    SELECT @adv = MAX(CalendarDate) FROM dbo.WorkCalendar WHERE IsWorkingDay = 1 AND CalendarDate <= DATEADD(DAY, 19, @p);
    SELECT @fin = MAX(CalendarDate) FROM dbo.WorkCalendar WHERE IsWorkingDay = 1 AND CalendarDate <= DATEADD(DAY, 7, @end);

    INSERT dbo.Accruals (EmployeeID, PayPeriod, AccrualDate, AccrualTypeID, Amount)
    SELECT w.EmployeeID, @p, @end, 5, CAST(ROUND(s.Salary * (5 + r2 % 21) / 100.0, -1) AS decimal(12,2))
    FROM (SELECT EmployeeID FROM dbo.WorkTime WHERE WorkDate BETWEEN @p AND @end GROUP BY EmployeeID HAVING COUNT(*) >= 10) w
    CROSS APPLY (SELECT TOP (1) Salary FROM dbo.EmployeePositionHistory h WHERE h.EmployeeID = w.EmployeeID AND h.StartDate <= @end ORDER BY h.StartDate DESC) s
    CROSS APPLY (SELECT HASHBYTES('MD5', CONCAT('bonus', w.EmployeeID, '|', DATEDIFF(MONTH, 0, @p))) h) z
    CROSS APPLY (SELECT CAST(SUBSTRING(h,1,2) AS int) r1, CAST(SUBSTRING(h,3,2) AS int) r2) r
    WHERE r1 % 100 < IIF(MONTH(@p) = 12, 60, 22);

    EXEC dbo.usp_CalculatePayroll @p;

    SELECT f.EmployeeID, f.NetPay, CAST(IIF(e.HireDate > @adv, 0, ROUND(f.NetPay * 0.4, 2)) AS decimal(12,2)) AS Adv,   -- прийнятим після дати авансу аванс не належить
           CAST(SUBSTRING(hd,1,2) AS int) % 100 AS dUnpaid, CAST(SUBSTRING(hd,3,2) AS int) % 100 AS dLate, 10 + CAST(SUBSTRING(hd,5,2) AS int) % 31 AS lateDays,
           CAST(SUBSTRING(he,1,2) AS int) % 1000 AS eUnpaid, IIF(CAST(SUBSTRING(HASHBYTES('MD5', CONCAT('pm', f.EmployeeID)),1,2) AS int) % 100 < 4, N'Готівка', N'Банківський переказ') AS Method
    INTO #n
    FROM dbo.fn_PayrollByPeriod(@p) f JOIN dbo.Employees e ON e.EmployeeID = f.EmployeeID
    CROSS APPLY (SELECT HASHBYTES('MD5', CONCAT('dp', e.DepartmentID, '|', DATEDIFF(MONTH, 0, @p))) hd, HASHBYTES('MD5', CONCAT('ep', e.EmployeeID, '|', DATEDIFF(MONTH, 0, @p))) he) q;

    INSERT dbo.Payments (EmployeeID, PayPeriod, PaymentDate, PaymentKind, PaymentMethod, Amount)
    SELECT EmployeeID, @p, @adv, N'Аванс', Method, Adv FROM #n WHERE Adv > 0;

    INSERT dbo.Payments (EmployeeID, PayPeriod, PaymentDate, PaymentKind, PaymentMethod, Amount)
    SELECT EmployeeID, @p, d.dt, N'Зарплата', Method, NetPay - Adv
    FROM #n CROSS APPLY (SELECT IIF(dLate < 3, DATEADD(DAY, lateDays, @fin), @fin) AS dt) d
    WHERE NetPay > Adv AND d.dt <= @today
      AND eUnpaid >= 4                                   -- 0,4 % депонованих сум
      AND NOT (@p >= '2026-08-01' AND dUnpaid < 15);     -- заборгованість останніх місяців

    DROP TABLE #n;
    IF MONTH(@p) = 12 OR @p = '2026-11-01' BEGIN DECLARE @y int = YEAR(@p); RAISERROR('Payroll %d done', 0, 1, @y) WITH NOWAIT; END;
    SET @p = DATEADD(MONTH, 1, @p);
END;
GO
