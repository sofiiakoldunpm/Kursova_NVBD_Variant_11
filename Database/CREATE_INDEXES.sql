/* Некластеризовані індекси під типові запити. Запускати після завантаження табеля. */
USE Kursova_Payroll;
GO
SET QUOTED_IDENTIFIER ON;
GO
-- вибірка працівників підрозділу / посади
CREATE INDEX IX_Employees_Department ON dbo.Employees (DepartmentID, DismissalDate) INCLUDE (PositionID, LastName, FirstName);
CREATE INDEX IX_Employees_Position   ON dbo.Employees (PositionID);
-- у працівника може бути лише один чинний запис історії
CREATE UNIQUE INDEX UX_History_Current ON dbo.EmployeePositionHistory (EmployeeID) WHERE EndDate IS NULL;
CREATE INDEX IX_Vacations_Employee ON dbo.Vacations (EmployeeID, StartDate) INCLUDE (EndDate, VacationTypeID);
-- розрахунок зарплати за місяць та інкрементальне вивантаження
CREATE INDEX IX_WorkTime_Date ON dbo.WorkTime (WorkDate) INCLUDE (EmployeeID, HoursWorked, HoursOvertime);
-- відомості за розрахунковий період
CREATE INDEX IX_Accruals_Period   ON dbo.Accruals   (PayPeriod, EmployeeID) INCLUDE (AccrualTypeID, Amount);
CREATE INDEX IX_Deductions_Period ON dbo.Deductions (PayPeriod, EmployeeID) INCLUDE (DeductionTypeID, Amount);
CREATE INDEX IX_Payments_Period   ON dbo.Payments   (PayPeriod, EmployeeID) INCLUDE (PaymentKind, PaymentDate, Amount);
CREATE INDEX IX_Payments_Employee ON dbo.Payments   (EmployeeID, PayPeriod) INCLUDE (Amount);
GO
