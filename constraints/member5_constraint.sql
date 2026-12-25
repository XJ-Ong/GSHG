/*
 Member      : Member 5
 Item        : Constraint
 Purpose     : Keep billing, payment and maintenance data valid
 Business rule supported : "Payments and refunds must be recorded so that the outstanding balance can be determined";
                           "Rooms taken out of service for maintenance cannot be assigned during the maintenance period"
 Approach    : CHECK constraints (re-runnable):
               1. PAYMENT.PaymentAmount > 0 and PaymentType is Payment or Refund. A refund is stored as a positive
                  amount with type 'Refund', so the sign never has to be guessed.
               2. BILL_LINE.LineAmount = Quantity * UnitPrice, and LineType is one of the known values.
                  A discount is a line with a negative unit price.
               3. ROOM_MAINTENANCE dates are in order.
 Justification : The balance query (M5-Q1, Q2) is SUM(lines) - (payments - refunds). If amounts could be zero,
                 negative or inconsistent with quantity x price, every balance and revenue figure would be wrong.
 Depends on  : PAYMENT, BILL_LINE, ROOM_MAINTENANCE
*/

USE GSHG;
GO

-- 1a. A payment or refund amount must be positive
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_PAYMENT_Amount' AND parent_object_id = OBJECT_ID('dbo.PAYMENT'))
BEGIN
    ALTER TABLE dbo.PAYMENT ADD CONSTRAINT CK_PAYMENT_Amount CHECK (PaymentAmount > 0);
END
GO

-- 1b. PaymentType is Payment or Refund
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_PAYMENT_Type' AND parent_object_id = OBJECT_ID('dbo.PAYMENT'))
BEGIN
    ALTER TABLE dbo.PAYMENT ADD CONSTRAINT CK_PAYMENT_Type CHECK (PaymentType IN ('Payment', 'Refund'));
END
GO

-- 2a. A bill line amount must equal quantity x unit price
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_BILL_LINE_Amount' AND parent_object_id = OBJECT_ID('dbo.BILL_LINE'))
BEGIN
    ALTER TABLE dbo.BILL_LINE ADD CONSTRAINT CK_BILL_LINE_Amount CHECK (LineAmount = Quantity * UnitPrice);
END
GO

-- 2b. Known bill line types
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_BILL_LINE_Type' AND parent_object_id = OBJECT_ID('dbo.BILL_LINE'))
BEGIN
    ALTER TABLE dbo.BILL_LINE
    ADD CONSTRAINT CK_BILL_LINE_Type
    CHECK (LineType IN ('Room', 'Service', 'Extra Item', 'Discount', 'Additional Charge'));
END
GO

-- 3. Maintenance cannot end before it starts
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_ROOM_MAINTENANCE_Dates' AND parent_object_id = OBJECT_ID('dbo.ROOM_MAINTENANCE'))
BEGIN
    ALTER TABLE dbo.ROOM_MAINTENANCE
    ADD CONSTRAINT CK_ROOM_MAINTENANCE_Dates
    CHECK (ExpectedCompletionDate >= MaintenanceStartDate
           AND (ActualCompletionDate IS NULL OR ActualCompletionDate >= MaintenanceStartDate));
END
GO
