/* Обмеження цілісності: UNIQUE, CHECK, FOREIGN KEY */
USE Kursova_Payroll;
GO
-- UNIQUE
ALTER TABLE dbo.Departments    ADD CONSTRAINT UQ_Departments_Name    UNIQUE (DepartmentName);
ALTER TABLE dbo.Positions      ADD CONSTRAINT UQ_Positions_Name      UNIQUE (PositionName);
ALTER TABLE dbo.VacationTypes  ADD CONSTRAINT UQ_VacationTypes_Name  UNIQUE (VacationTypeName);
ALTER TABLE dbo.AccrualTypes   ADD CONSTRAINT UQ_AccrualTypes_Name   UNIQUE (AccrualTypeName);
ALTER TABLE dbo.DeductionTypes ADD CONSTRAINT UQ_DeductionTypes_Name UNIQUE (DeductionTypeName);
ALTER TABLE dbo.Employees      ADD CONSTRAINT UQ_Employees_Number    UNIQUE (PersonnelNumber);
ALTER TABLE dbo.WorkTime       ADD CONSTRAINT UQ_WorkTime_EmployeeDate UNIQUE (EmployeeID, WorkDate);
ALTER TABLE dbo.EmployeePositionHistory ADD CONSTRAINT UQ_History_EmployeeStart UNIQUE (EmployeeID, StartDate);
ALTER TABLE dbo.Accruals       ADD CONSTRAINT UQ_Accruals_Period   UNIQUE (EmployeeID, PayPeriod, AccrualTypeID);
ALTER TABLE dbo.Deductions     ADD CONSTRAINT UQ_Deductions_Period UNIQUE (EmployeeID, PayPeriod, DeductionTypeID);
GO
-- CHECK
ALTER TABLE dbo.Departments ADD CONSTRAINT CK_Departments_Type CHECK (DepartmentType IN (N'Офіс', N'Технічний', N'Виробництво'));
ALTER TABLE dbo.Positions   ADD CONSTRAINT CK_Positions_Salary CHECK (BaseSalary > 0),
    CONSTRAINT CK_Positions_Category CHECK (PositionCategory IN (N'Керівники', N'Фахівці', N'Службовці', N'Робітники'));
ALTER TABLE dbo.VacationTypes  ADD CONSTRAINT CK_VacationTypes_Rate  CHECK (PayRate BETWEEN 0 AND 1);
ALTER TABLE dbo.DeductionRates ADD CONSTRAINT CK_DeductionRates_Rate CHECK (Rate BETWEEN 0 AND 1);
ALTER TABLE dbo.WorkCalendar   ADD CONSTRAINT CK_WorkCalendar_Holiday CHECK (IsHoliday = 0 OR HolidayName IS NOT NULL);
ALTER TABLE dbo.Employees ADD
    CONSTRAINT CK_Employees_Dates CHECK (DismissalDate IS NULL OR DismissalDate >= HireDate),
    CONSTRAINT CK_Employees_Age   CHECK (DATEADD(YEAR, 16, BirthDate) <= HireDate);
ALTER TABLE dbo.EmployeePositionHistory ADD
    CONSTRAINT CK_History_Dates  CHECK (EndDate IS NULL OR EndDate >= StartDate),
    CONSTRAINT CK_History_Salary CHECK (Salary > 0);
ALTER TABLE dbo.Vacations ADD CONSTRAINT CK_Vacations_Dates CHECK (EndDate >= StartDate);
ALTER TABLE dbo.WorkTime ADD
    CONSTRAINT CK_WorkTime_Hours    CHECK (HoursWorked BETWEEN 0 AND 12),
    CONSTRAINT CK_WorkTime_Overtime CHECK (HoursOvertime BETWEEN 0 AND 8);
ALTER TABLE dbo.Accruals ADD
    CONSTRAINT CK_Accruals_Amount CHECK (Amount > 0),
    CONSTRAINT CK_Accruals_Period CHECK (DAY(PayPeriod) = 1);
ALTER TABLE dbo.Deductions ADD
    CONSTRAINT CK_Deductions_Amount CHECK (Amount > 0),
    CONSTRAINT CK_Deductions_Period CHECK (DAY(PayPeriod) = 1);
ALTER TABLE dbo.Payments ADD
    CONSTRAINT CK_Payments_Amount CHECK (Amount > 0),
    CONSTRAINT CK_Payments_Period CHECK (DAY(PayPeriod) = 1 AND PaymentDate >= PayPeriod),
    CONSTRAINT CK_Payments_Kind   CHECK (PaymentKind IN (N'Аванс', N'Зарплата')),
    CONSTRAINT CK_Payments_Method CHECK (PaymentMethod IN (N'Банківський переказ', N'Готівка'));
ALTER TABLE dbo.PayrollAudit ADD CONSTRAINT CK_PayrollAudit_Action CHECK (ActionType IN ('U','D'));
GO
-- FOREIGN KEY
ALTER TABLE dbo.DeductionRates ADD CONSTRAINT FK_DeductionRates_Type FOREIGN KEY (DeductionTypeID) REFERENCES dbo.DeductionTypes(DeductionTypeID);
ALTER TABLE dbo.Employees ADD
    CONSTRAINT FK_Employees_Department FOREIGN KEY (DepartmentID) REFERENCES dbo.Departments(DepartmentID),
    CONSTRAINT FK_Employees_Position   FOREIGN KEY (PositionID)   REFERENCES dbo.Positions(PositionID);
ALTER TABLE dbo.EmployeePositionHistory ADD
    CONSTRAINT FK_History_Employee   FOREIGN KEY (EmployeeID)   REFERENCES dbo.Employees(EmployeeID),
    CONSTRAINT FK_History_Department FOREIGN KEY (DepartmentID) REFERENCES dbo.Departments(DepartmentID),
    CONSTRAINT FK_History_Position   FOREIGN KEY (PositionID)   REFERENCES dbo.Positions(PositionID);
ALTER TABLE dbo.Vacations ADD
    CONSTRAINT FK_Vacations_Employee FOREIGN KEY (EmployeeID)     REFERENCES dbo.Employees(EmployeeID),
    CONSTRAINT FK_Vacations_Type     FOREIGN KEY (VacationTypeID) REFERENCES dbo.VacationTypes(VacationTypeID);
ALTER TABLE dbo.WorkTime ADD
    CONSTRAINT FK_WorkTime_Employee FOREIGN KEY (EmployeeID) REFERENCES dbo.Employees(EmployeeID),
    CONSTRAINT FK_WorkTime_Calendar FOREIGN KEY (WorkDate)   REFERENCES dbo.WorkCalendar(CalendarDate);
ALTER TABLE dbo.Accruals ADD
    CONSTRAINT FK_Accruals_Employee FOREIGN KEY (EmployeeID)    REFERENCES dbo.Employees(EmployeeID),
    CONSTRAINT FK_Accruals_Type     FOREIGN KEY (AccrualTypeID) REFERENCES dbo.AccrualTypes(AccrualTypeID);
ALTER TABLE dbo.Deductions ADD
    CONSTRAINT FK_Deductions_Employee FOREIGN KEY (EmployeeID)      REFERENCES dbo.Employees(EmployeeID),
    CONSTRAINT FK_Deductions_Type     FOREIGN KEY (DeductionTypeID) REFERENCES dbo.DeductionTypes(DeductionTypeID);
ALTER TABLE dbo.Payments ADD CONSTRAINT FK_Payments_Employee FOREIGN KEY (EmployeeID) REFERENCES dbo.Employees(EmployeeID);
GO
