/*
 Member      : Member 5
 Item        : Trigger
 Purpose     : Stop overpayments and over-refunds
 Business rule supported : "Payments and refunds must be recorded so that the outstanding balance can be determined"
 Approach    : AFTER INSERT, UPDATE trigger on PAYMENT and AFTER INSERT, UPDATE, DELETE trigger on BILL_LINE.
                 For every bill touched by the statement (inserted and deleted) it works out
                 net paid = SUM(Payments) - SUM(Refunds)
               and rejects the change when
                 net paid is below 0 (a refund larger than what was paid), or
                 net paid is above the bill total (SUM of BILL_LINE.LineAmount).
               A bill must therefore have its lines (sp_GenerateFinalBill) before payments are recorded.
 Justification : The check compares aggregates of two other tables (PAYMENT and BILL_LINE), which a CHECK
                 constraint cannot do. Checking both sides of an UPDATE and guarding BILL_LINE changes
                 keeps the outstanding balance from becoming negative.
 Depends on  : PAYMENT, BILL_LINE
*/

USE GSHG;
GO

CREATE OR ALTER TRIGGER trg_ValidatePaymentBalance
ON PAYMENT
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM (
                SELECT BillID FROM inserted
                UNION                       -- include the old bill when a payment is moved
                SELECT BillID FROM deleted
             ) b
        CROSS APPLY (
            SELECT ISNULL(SUM(CASE WHEN p.PaymentType = 'Refund' THEN -p.PaymentAmount ELSE p.PaymentAmount END), 0) AS NetPaid
            FROM PAYMENT p WHERE p.BillID = b.BillID
        ) paid
        CROSS APPLY (
            SELECT ISNULL(SUM(bl.LineAmount), 0) AS BillTotal
            FROM BILL_LINE bl WHERE bl.BillID = b.BillID
        ) tot
        WHERE paid.NetPaid < 0
           OR paid.NetPaid > tot.BillTotal
    )
    BEGIN
        RAISERROR ('Payment rejected: net payments would be negative or would exceed the bill total.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

-- Same invariant from the bill side: adding, changing or deleting a line must not
-- leave recorded net payments above the new bill total or below zero.
CREATE OR ALTER TRIGGER trg_ValidateBillLineBalance
ON BILL_LINE
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM (
                SELECT BillID FROM inserted
                UNION
                SELECT BillID FROM deleted
             ) b
        CROSS APPLY (
            SELECT ISNULL(SUM(CASE WHEN p.PaymentType = 'Refund' THEN -p.PaymentAmount ELSE p.PaymentAmount END), 0) AS NetPaid
            FROM PAYMENT p WHERE p.BillID = b.BillID
        ) paid
        CROSS APPLY (
            SELECT ISNULL(SUM(bl.LineAmount), 0) AS BillTotal
            FROM BILL_LINE bl WHERE bl.BillID = b.BillID
        ) tot
        WHERE paid.NetPaid < 0
           OR paid.NetPaid > tot.BillTotal
    )
    BEGIN
        RAISERROR ('Bill line rejected: net payments would be negative or would exceed the bill total.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO
