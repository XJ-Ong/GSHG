/*
 Member      : Member 5
 Item        : Verification / test script (NOT part of the build)
 Purpose     : Show that the constraints, trigger and procedure enforce their rules.
               Every change is rolled back or deleted, so the seed data is left untouched.
 Depends on  : create_tables.sql + seed_data.sql loaded, then Member 5's constraint, trigger and procedure scripts
*/

USE GSHG;
GO

PRINT '=== CONSTRAINT: payment amount must be > 0 (expect BLOCK) ===';
BEGIN TRY
    INSERT INTO PAYMENT (BillID, PaymentAmount, PaymentMethod, PaymentType) VALUES (2, -20.00, 'Cash', 'Payment');
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== CONSTRAINT: bill line amount must equal quantity x unit price (expect BLOCK) ===';
BEGIN TRY
    INSERT INTO BILL_LINE (BillID, LineType, Description, Quantity, UnitPrice, LineAmount)
    VALUES (2, 'Service', 'Wrong total', 2, 10.00, 25.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== CONSTRAINT: payment type must be Payment or Refund (expect BLOCK) ===';
BEGIN TRY
    INSERT INTO PAYMENT (BillID, PaymentAmount, PaymentMethod, PaymentType) VALUES (2, 10.00, 'Cash', 'Invalid');
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== CONSTRAINT: bill line type must be a known value (expect BLOCK) ===';
BEGIN TRY
    INSERT INTO BILL_LINE (BillID, LineType, Description, Quantity, UnitPrice, LineAmount)
    VALUES (2, 'Unknown', 'Bad type', 1, 10.00, 10.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== CONSTRAINT: maintenance cannot end before it starts (expect BLOCK) ===';
BEGIN TRY
    INSERT INTO ROOM_MAINTENANCE (RoomID, MaintenanceStartDate, ExpectedCompletionDate, MaintenanceReason, MaintenanceStatus)
    VALUES (1, '2027-02-10T09:00:00', '2027-02-09T09:00:00', 'Test', 'Scheduled');
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== TRIGGER: overpay bill 2 (balance 355.00, try 400.00) (expect ROLLBACK) ===';
BEGIN TRY
    INSERT INTO PAYMENT (BillID, PaymentAmount, PaymentMethod, PaymentType) VALUES (2, 400.00, 'Cash', 'Payment');
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== TRIGGER: refund larger than net paid on bill 2 (net 450.00, try 500.00) (expect ROLLBACK) ===';
BEGIN TRY
    INSERT INTO PAYMENT (BillID, PaymentAmount, PaymentMethod, PaymentType) VALUES (2, 500.00, 'Cash', 'Refund');
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== TRIGGER: bill line must not reduce a paid bill below net payments (expect ROLLBACK) ===';
BEGIN TRY
    INSERT INTO BILL_LINE (BillID, LineType, Description, Quantity, UnitPrice, LineAmount)
    VALUES (1, 'Discount', 'Excessive discount', 1, -500.00, -500.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== TRIGGER: moving a payment between bills must keep both bills valid (expect ROLLBACK) ===';
BEGIN TRAN;
BEGIN TRY
    UPDATE PAYMENT SET PaymentAmount = 100.00 WHERE PaymentID = 1;
    UPDATE PAYMENT SET BillID = 1 WHERE PaymentID = 3;
    PRINT '   UNEXPECTED: update succeeded.';
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH;
GO

PRINT '=== TRIGGER: valid payment of 355.00 clears bill 2 (expect SUCCESS, then removed) ===';
BEGIN TRY
    INSERT INTO PAYMENT (BillID, PaymentAmount, PaymentMethod, PaymentType, ReferenceNo)
    VALUES (2, 355.00, 'Cash', 'Payment', 'TEST-CLEAR');
    PRINT '   OK: payment accepted.';
    DELETE FROM PAYMENT WHERE ReferenceNo = 'TEST-CLEAR';
    PRINT '   (cleanup) test payment removed.';
END TRY
BEGIN CATCH
    PRINT '   UNEXPECTED BLOCK -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== PROCEDURE: sp_GenerateFinalBill on a reservation that is not Checked Out (expect THROW 55002) ===';
BEGIN TRY
    EXEC sp_GenerateFinalBill @ReservationID = 12;
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== PROCEDURE: sp_GenerateFinalBill on reservation 1, which already has a bill (expect THROW 55003) ===';
BEGIN TRY
    EXEC sp_GenerateFinalBill @ReservationID = 1;
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== PROCEDURE: discount larger than the charges (expect THROW 55005) ===';
BEGIN TRAN;
    UPDATE RESERVATION SET ReservationStatus = 'Checked Out' WHERE ReservationID = 12;
    BEGIN TRY
        EXEC sp_GenerateFinalBill @ReservationID = 12, @DiscountAmount = 2000.00;
        PRINT '   UNEXPECTED: bill created.';
    END TRY
    BEGIN CATCH
        PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
    END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== PROCEDURE: create a bill for reservation 12 after pretending it checked out (rolled back at the end) ===';
-- Reservation 12: one Suite room (1500.00) + services (105.00 + 90.00).
-- With a 100.00 discount the expected total is 1595.00.
BEGIN TRAN;
    UPDATE RESERVATION SET ReservationStatus = 'Checked Out' WHERE ReservationID = 12;
    EXEC sp_GenerateFinalBill @ReservationID = 12, @DiscountAmount = 100.00, @DiscountDescription = 'Loyalty discount';
    SELECT BillLineID, LineType, Description, Quantity, UnitPrice, LineAmount
    FROM BILL_LINE WHERE BillID = (SELECT BillID FROM BILL WHERE ReservationID = 12);
ROLLBACK;
GO

PRINT 'All Member 5 tests complete. Seed data unchanged.';
GO
