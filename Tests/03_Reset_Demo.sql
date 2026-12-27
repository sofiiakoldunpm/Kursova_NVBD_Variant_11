/* Повертає базу й сховище до стану на 30.11.2026, щоб повторити демонстрацію:
   Import_Timesheets → (за бажання usp_CalculatePayroll '2026-12-01') → Load_DW.
   Видаляє лише грудневі дані: табель, розрахунок, переведення й прийняття від 01.12.2026. */
USE Kursova_Payroll;
GO
SET NOCOUNT, XACT_ABORT, QUOTED_IDENTIFIER ON;
DECLARE @from date = '2026-12-01';
BEGIN TRAN;
ALTER TABLE dbo.Employees DISABLE TRIGGER TR_Employees_History;
ALTER TABLE dbo.Accruals  DISABLE TRIGGER TR_Accruals_Audit;
DELETE dbo.Payments   WHERE PayPeriod >= @from;
DELETE dbo.Deductions WHERE PayPeriod >= @from;
DELETE dbo.Accruals   WHERE PayPeriod >= @from;
DELETE dbo.WorkTime   WHERE WorkDate  >= @from;
UPDATE dbo.Employees SET DismissalDate = NULL WHERE DismissalDate >= @from;
DELETE dbo.EmployeePositionHistory WHERE StartDate >= @from;
DELETE dbo.Employees WHERE HireDate >= @from;
UPDATE h SET EndDate = NULL FROM dbo.EmployeePositionHistory h WHERE EndDate >= DATEADD(DAY, -1, @from)
    AND NOT EXISTS (SELECT 1 FROM dbo.EmployeePositionHistory n WHERE n.EmployeeID = h.EmployeeID AND n.StartDate > h.StartDate)
    AND EXISTS (SELECT 1 FROM dbo.Employees e WHERE e.EmployeeID = h.EmployeeID AND e.DismissalDate IS NULL);
UPDATE e SET DepartmentID = h.DepartmentID, PositionID = h.PositionID
FROM dbo.Employees e JOIN dbo.EmployeePositionHistory h ON h.EmployeeID = e.EmployeeID AND h.EndDate IS NULL
WHERE e.DepartmentID <> h.DepartmentID OR e.PositionID <> h.PositionID;
ALTER TABLE dbo.Employees ENABLE TRIGGER TR_Employees_History;
ALTER TABLE dbo.Accruals  ENABLE TRIGGER TR_Accruals_Audit;
COMMIT;
GO
USE Kursova_Payroll_DW;
GO
SET NOCOUNT, XACT_ABORT, QUOTED_IDENTIFIER ON;
BEGIN TRAN;
DELETE f FROM dbo.FactWorkTime f WHERE NOT EXISTS (SELECT 1 FROM Kursova_Payroll.dbo.WorkTime w WHERE w.WorkTimeID = f.WorkTimeID) AND f.DateKey >= 20261201;
DELETE dbo.FactPayroll WHERE PeriodKey >= 202612;
DELETE dbo.FactDepartmentMonth WHERE MonthKey >= 202612;
DELETE dbo.DimEmployee WHERE ValidFrom >= '2026-12-01';
UPDATE d SET ValidTo = h.EndDate, IsCurrent = IIF(h.EndDate IS NULL, 1, 0), DismissalDate = e.DismissalDate
FROM dbo.DimEmployee d JOIN Kursova_Payroll.dbo.EmployeePositionHistory h ON h.EmployeeID = d.EmployeeID AND h.StartDate = d.ValidFrom
JOIN Kursova_Payroll.dbo.Employees e ON e.EmployeeID = d.EmployeeID
WHERE ISNULL(d.ValidTo, '9999-12-31') <> ISNULL(h.EndDate, '9999-12-31') OR ISNULL(d.DismissalDate, '9999-12-31') <> ISNULL(e.DismissalDate, '9999-12-31');
UPDATE etl.Watermark SET LastID = CASE SourceTable
    WHEN 'WorkTime'   THEN (SELECT MAX(WorkTimeID)  FROM Kursova_Payroll.dbo.WorkTime)
    WHEN 'Accruals'   THEN (SELECT MAX(AccrualID)   FROM Kursova_Payroll.dbo.Accruals)
    WHEN 'Deductions' THEN (SELECT MAX(DeductionID) FROM Kursova_Payroll.dbo.Deductions)
    WHEN 'Payments'   THEN (SELECT MAX(PaymentID)   FROM Kursova_Payroll.dbo.Payments) END WHERE LastID > 0;
COMMIT;
PRINT N'Готово: база й сховище повернуті до стану на 30.11.2026.';
GO