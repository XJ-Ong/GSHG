/*
 Member      : Member 5
 Item        : Optimisation Strategy
 Purpose     : Speed up the billing, payment and maintenance reports (M5-Q1 to M5-Q7)
 Approach    : (a) Covering indexes on the child tables of BILL (BILL_LINE and PAYMENT) so a balance
                   is computed from the indexes alone;
               (b) a filtered index that holds only the open maintenance periods.
 Justification : A balance is SUM(BILL_LINE) - SUM(PAYMENT) for one bill. Foreign keys are not indexed
                 automatically in SQL Server, so without these indexes every balance is a table scan.
                 "Rooms currently under maintenance" (Q3) only ever needs the few rows with no actual
                 completion date; a filtered index is tiny and always up to date.
 Depends on  : BILL_LINE, PAYMENT, ROOM_MAINTENANCE
*/

USE GSHG;
GO

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- 1. Bill lines by bill and type (Q1, Q2, Q6)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_BILL_LINE_Bill_Type' AND object_id = OBJECT_ID('dbo.BILL_LINE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_BILL_LINE_Bill_Type
    ON dbo.BILL_LINE (BillID, LineType)
    INCLUDE (LineAmount);
END
GO

-- 2. Payments by bill (Q1, Q2, Q5, trg_ValidatePaymentBalance)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_PAYMENT_Bill' AND object_id = OBJECT_ID('dbo.PAYMENT'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_PAYMENT_Bill
    ON dbo.PAYMENT (BillID)
    INCLUDE (PaymentDate, PaymentAmount, PaymentMethod, PaymentType);
END
GO

-- 3. Open maintenance periods only (Q3, Q7)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ROOM_MAINTENANCE_Open' AND object_id = OBJECT_ID('dbo.ROOM_MAINTENANCE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_ROOM_MAINTENANCE_Open
    ON dbo.ROOM_MAINTENANCE (RoomID)
    INCLUDE (MaintenanceStartDate, ExpectedCompletionDate, MaintenanceStatus)
    WHERE ActualCompletionDate IS NULL;
END
GO
