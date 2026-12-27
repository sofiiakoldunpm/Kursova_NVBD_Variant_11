/* Тригери для правил, які не можна виразити через CHECK */
USE Kursova_Payroll;
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- 1. Табель: лише в період роботи та не під час відпустки/лікарняного
CREATE OR ALTER TRIGGER dbo.TR_WorkTime_Validate ON dbo.WorkTime
AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Employees e ON e.EmployeeID = i.EmployeeID
               WHERE i.WorkDate < e.HireDate OR i.WorkDate > e.DismissalDate)
        THROW 50001, N'Робочий час поза періодом роботи працівника.', 1;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Vacations v
                 ON v.EmployeeID = i.EmployeeID AND i.WorkDate BETWEEN v.StartDate AND v.EndDate)
        THROW 50002, N'Працівник у цей день перебуває у відпустці або на лікарняному.', 1;
END;
GO
-- 2. Відпустки: без перетинів між собою та з уже відпрацьованими днями
CREATE OR ALTER TRIGGER dbo.TR_Vacations_Validate ON dbo.Vacations
AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Vacations v
                 ON v.EmployeeID = i.EmployeeID AND v.VacationID <> i.VacationID
                AND v.StartDate <= i.EndDate AND v.EndDate >= i.StartDate)
        THROW 50003, N'Періоди відпусток працівника перетинаються.', 1;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Employees e ON e.EmployeeID = i.EmployeeID
               WHERE i.StartDate < e.HireDate OR i.EndDate > e.DismissalDate)
        THROW 50004, N'Відпустка поза періодом роботи працівника.', 1;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.WorkTime w
                 ON w.EmployeeID = i.EmployeeID AND w.WorkDate BETWEEN i.StartDate AND i.EndDate)
        THROW 50005, N'За цей період уже обліковано робочий час.', 1;
END;
GO
-- 3. Прийняття, переведення та звільнення автоматично ведуть історію посад
CREATE OR ALTER TRIGGER dbo.TR_Employees_History ON dbo.Employees
AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @today date = CAST(SYSDATETIME() AS date);

    INSERT dbo.EmployeePositionHistory (EmployeeID, DepartmentID, PositionID, StartDate, EndDate, Salary)
    SELECT i.EmployeeID, i.DepartmentID, i.PositionID, i.HireDate, i.DismissalDate, p.BaseSalary
    FROM inserted i JOIN dbo.Positions p ON p.PositionID = i.PositionID
    WHERE NOT EXISTS (SELECT 1 FROM deleted d WHERE d.EmployeeID = i.EmployeeID);

    -- переведення: закрити чинний запис і відкрити новий
    DECLARE @moved TABLE (EmployeeID int PRIMARY KEY, DepartmentID int, PositionID int);
    INSERT @moved
    SELECT i.EmployeeID, i.DepartmentID, i.PositionID
    FROM inserted i JOIN deleted d ON d.EmployeeID = i.EmployeeID
    WHERE i.DismissalDate IS NULL AND (i.DepartmentID <> d.DepartmentID OR i.PositionID <> d.PositionID);

    -- повторне переведення того самого дня лише виправляє запис
    UPDATE h SET DepartmentID = m.DepartmentID, PositionID = m.PositionID, Salary = p.BaseSalary
    FROM dbo.EmployeePositionHistory h JOIN @moved m ON m.EmployeeID = h.EmployeeID
    JOIN dbo.Positions p ON p.PositionID = m.PositionID
    WHERE h.EndDate IS NULL AND h.StartDate >= @today;

    UPDATE h SET EndDate = DATEADD(DAY, -1, @today)
    FROM dbo.EmployeePositionHistory h JOIN @moved m ON m.EmployeeID = h.EmployeeID
    WHERE h.EndDate IS NULL AND h.StartDate < @today;

    INSERT dbo.EmployeePositionHistory (EmployeeID, DepartmentID, PositionID, StartDate, EndDate, Salary)
    SELECT m.EmployeeID, m.DepartmentID, m.PositionID, @today, NULL, p.BaseSalary
    FROM @moved m JOIN dbo.Positions p ON p.PositionID = m.PositionID
    WHERE NOT EXISTS (SELECT 1 FROM dbo.EmployeePositionHistory h WHERE h.EmployeeID = m.EmployeeID AND h.EndDate IS NULL);

    -- звільнення
    UPDATE h SET EndDate = i.DismissalDate
    FROM dbo.EmployeePositionHistory h
    JOIN inserted i ON i.EmployeeID = h.EmployeeID
    JOIN deleted  d ON d.EmployeeID = i.EmployeeID
    WHERE d.DismissalDate IS NULL AND i.DismissalDate IS NOT NULL AND h.EndDate IS NULL;
END;
GO
-- 4. Виплати за розрахований період не перевищують суму «до виплати»
CREATE OR ALTER TRIGGER dbo.TR_Payments_Limit ON dbo.Payments
AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM (SELECT DISTINCT EmployeeID, PayPeriod FROM inserted) k
        CROSS APPLY (SELECT SUM(Amount) s FROM dbo.Accruals   a WHERE a.EmployeeID = k.EmployeeID AND a.PayPeriod = k.PayPeriod) a
        CROSS APPLY (SELECT ISNULL(SUM(Amount), 0) s FROM dbo.Deductions d WHERE d.EmployeeID = k.EmployeeID AND d.PayPeriod = k.PayPeriod) d
        CROSS APPLY (SELECT SUM(Amount) s FROM dbo.Payments   p WHERE p.EmployeeID = k.EmployeeID AND p.PayPeriod = k.PayPeriod) p
        WHERE a.s IS NOT NULL            -- аванс до розрахунку місяця дозволено
          AND p.s > a.s - d.s)
        THROW 50006, N'Сума виплат перевищує нараховане до виплати за період.', 1;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Employees e ON e.EmployeeID = i.EmployeeID WHERE i.PaymentDate < e.HireDate)
        THROW 50007, N'Дата виплати раніша за дату прийняття працівника.', 1;
END;
GO
-- 5. Аудит змін і видалень нарахувань
CREATE OR ALTER TRIGGER dbo.TR_Accruals_Audit ON dbo.Accruals
AFTER UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.PayrollAudit (TableName, RecordID, EmployeeID, ActionType, OldAmount, NewAmount)
    SELECT N'Accruals', d.AccrualID, d.EmployeeID, CASE WHEN i.AccrualID IS NULL THEN 'D' ELSE 'U' END, d.Amount, i.Amount
    FROM deleted d LEFT JOIN inserted i ON i.AccrualID = d.AccrualID
    WHERE i.AccrualID IS NULL OR i.Amount <> d.Amount;
END;
GO
