/* Тести обмежень, тригерів і процедур. Кожен тест відкочується, дані не змінюються. */
USE Kursova_Payroll;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
CREATE TABLE #t (n int IDENTITY, Test nvarchar(120), Expected int, Stmt nvarchar(max));   -- Expected: номер помилки, 0 – має виконатися
DECLARE @r TABLE (n int, Test nvarchar(120), Expected int, Actual int, Msg nvarchar(200));
INSERT #t (Test, Expected, Stmt) VALUES
 (N'CHECK: понад 12 годин за день',            547,  N'UPDATE TOP (1) dbo.WorkTime SET HoursWorked = 13'),
 (N'CHECK: від''ємний оклад',                   547,  N'UPDATE TOP (1) dbo.Positions SET BaseSalary = -1'),
 (N'CHECK: звільнення раніше за прийняття',    547,  N'UPDATE TOP (1) dbo.Employees SET DismissalDate = DATEADD(DAY,-1,HireDate)'),
 (N'CHECK: невідомий спосіб виплати',          547,  N'UPDATE TOP (1) dbo.Payments SET PaymentMethod = N''Криптовалюта'''),
 (N'FOREIGN KEY: неіснуючий підрозділ',        547,  N'UPDATE TOP (1) dbo.Employees SET DepartmentID = 999'),
 (N'UNIQUE: дубль дня в табелі',               2627, N'INSERT dbo.WorkTime (EmployeeID, WorkDate, HoursWorked) SELECT TOP (1) EmployeeID, WorkDate, 8 FROM dbo.WorkTime'),
 (N'UNIQUE: дубль табельного номера',          2627, N'UPDATE dbo.Employees SET PersonnelNumber = ''0000001'' WHERE EmployeeID = 2'),
 (N'Тригер: табель до прийняття',              50001,N'INSERT dbo.WorkTime (EmployeeID, WorkDate, HoursWorked) SELECT TOP (1) EmployeeID, DATEADD(DAY,-1,HireDate), 8 FROM dbo.Employees'),
 (N'Тригер: табель під час відпустки',         50002,N'INSERT dbo.WorkTime (EmployeeID, WorkDate, HoursWorked) SELECT TOP (1) EmployeeID, StartDate, 8 FROM dbo.Vacations'),
 (N'Тригер: перетин відпусток',                50003,N'INSERT dbo.Vacations (EmployeeID, VacationTypeID, StartDate, EndDate) SELECT TOP (1) EmployeeID, 1, StartDate, EndDate FROM dbo.Vacations'),
 (N'Тригер: відпустка до прийняття',           50004,N'INSERT dbo.Vacations (EmployeeID, VacationTypeID, StartDate, EndDate) SELECT TOP (1) EmployeeID, 1, DATEADD(DAY,-9,HireDate), DATEADD(DAY,-5,HireDate) FROM dbo.Employees'),
 (N'Тригер: відпустка на відпрацьований день', 50005,N'INSERT dbo.Vacations (EmployeeID, VacationTypeID, StartDate, EndDate) SELECT TOP (1) EmployeeID, 1, WorkDate, WorkDate FROM dbo.WorkTime'),
 (N'Тригер: переплата',                        50006,N'INSERT dbo.Payments (EmployeeID, PayPeriod, PaymentDate, PaymentKind, PaymentMethod, Amount) SELECT TOP (1) EmployeeID, PayPeriod, AccrualDate, N''Зарплата'', N''Готівка'', 9999999 FROM dbo.Accruals'),
 (N'Тригер: виплата до прийняття',              50007,N'INSERT dbo.Payments (EmployeeID, PayPeriod, PaymentDate, PaymentKind, PaymentMethod, Amount) SELECT TOP (1) EmployeeID, ''2005-01-01'', ''2005-01-20'', N''Аванс'', N''Готівка'', 1 FROM dbo.Employees'),
 (N'Тригер: аудит зміни нарахування',          0,    N'UPDATE dbo.Accruals SET Amount += 1 WHERE AccrualID = (SELECT MIN(AccrualID) FROM dbo.Accruals); IF NOT EXISTS (SELECT 1 FROM dbo.PayrollAudit WHERE ActionType = ''U'' AND NewAmount = OldAmount + 1) THROW 59999, N''Немає запису аудиту'', 1;'),
 (N'Процедура: перерахунок виплаченого місяця',50014,N'EXEC dbo.usp_CalculatePayroll ''2026-10-01'''),
 (N'Процедури: прийняття → переведення → звільнення', 0, N'DECLARE @id int, @d date = CAST(SYSDATETIME() AS date), @h date = ''2026-12-01'';
   EXEC dbo.usp_HireEmployee N''Тестовий'', N''Тест'', NULL, ''1990-01-01'', @h, 1, 5, @id OUTPUT;
   EXEC dbo.usp_TransferEmployee @id, 1, 4;
   IF (SELECT COUNT(*) FROM dbo.EmployeePositionHistory WHERE EmployeeID = @id) <> 2 THROW 59998, N''Історія посад не оновилась'', 1;
   EXEC dbo.usp_DismissEmployee @id, @d;
   IF EXISTS (SELECT 1 FROM dbo.EmployeePositionHistory WHERE EmployeeID = @id AND EndDate IS NULL) THROW 59997, N''Історію не закрито'', 1;'),
 (N'Грудень 2026: табель → розрахунок → виплата', 0, N'INSERT dbo.WorkTime (EmployeeID, WorkDate, HoursWorked) SELECT e.EmployeeID, ''2026-12-01'', 8 FROM dbo.Employees e WHERE e.DismissalDate IS NULL AND e.HireDate < ''2026-12-01'' AND e.DepartmentID = 2;
   EXEC dbo.usp_CalculatePayroll ''2026-12-01'';
   DECLARE @x TABLE (c int); INSERT @x EXEC dbo.usp_PayDepartment 2, ''2026-12-01'', ''2026-12-31'';
   IF ISNULL((SELECT c FROM @x), 0) = 0 THROW 59996, N''Нікому не виплачено'', 1;
   IF EXISTS (SELECT 1 FROM dbo.fn_PayrollByPeriod(''2026-12-01'') f JOIN dbo.Employees e ON e.EmployeeID = f.EmployeeID WHERE e.DepartmentID = 2 AND f.Debt <> 0) THROW 59995, N''Борг не закрито'', 1;');

DECLARE @n int = 1, @s nvarchar(max), @act int, @msg nvarchar(200);
WHILE @n <= (SELECT MAX(n) FROM #t)
BEGIN
    SELECT @s = Stmt FROM #t WHERE n = @n; SELECT @act = 0, @msg = N'';
    BEGIN TRAN;
    BEGIN TRY EXEC (@s); END TRY
    BEGIN CATCH SELECT @act = ERROR_NUMBER(), @msg = LEFT(ERROR_MESSAGE(), 200); END CATCH;
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r SELECT n, Test, Expected, @act, @msg FROM #t WHERE n = @n;
    SET @n += 1;
END;
SELECT n, Test, Expected, Actual, IIF(Expected = Actual, 'OK', 'FAIL') AS Result, IIF(Expected = Actual, '', Msg) AS Msg FROM @r ORDER BY n;
SELECT SUM(IIF(Expected = Actual, 1, 0)) AS Passed, COUNT(*) AS Total FROM @r;
GO
