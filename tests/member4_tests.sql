/*
 Member      : Member 4
 Item        : Verification / test script (NOT part of the build)
 Purpose     : Show that Member 4's constraint, trigger and stored procedure enforce their rules.
               Every change is undone at the end of each test, so the seed data is left untouched.
 Depends on  : create_tables.sql + seed_data.sql loaded, then Member 4's constraint, trigger and procedure scripts
 Seed used   : Reservation 12 (Confirmed, hotel 1, 3 nights, room charge 1500.00 -> first night 500.00, check-in 2026-12-20 14:00)
               Reservation 13 (Confirmed, hotel 2, 2 nights, room charge 460.00  -> first night 230.00, check-in 2026-12-15 14:00)
               Reservation 14 (Pending,   hotel 1, 2 nights, room charge 360.00  -> first night 180.00, check-in 2027-01-10 14:00)
               Hotel check-in time is 14:00. A cancellation less than 48 hours before check-in costs the first night.
*/

USE GSHG;
GO

PRINT 'MEMBER 4 - CONSTRAINT TEST';
GO

PRINT '=== CONSTRAINT: cancellation charge cannot be negative (expect BLOCK) ===';
BEGIN TRY
    INSERT INTO CANCELLATION (ReservationID, CancellationDate, CancellationReason, CancellationCharge)
    VALUES (14, '2026-12-25T10:00:00', 'Test', -10.00);
    PRINT '   UNEXPECTED: insert succeeded.';
    DELETE FROM CANCELLATION WHERE ReservationID = 14;
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO


PRINT '';
PRINT 'MEMBER 4 - TRIGGER AND PROCEDURE TESTS';
GO

PRINT '=== PROCEDURE + TRIGGER: cancel reservation 13 at 26 hours before check-in (expect charge 230.00, status Cancelled) ===';
EXEC usp_RecordReservationCancellation
     @ReservationID = 13, @CancellationReason = 'Test: inside 48 hours', @CancellationDate = '2026-12-14T12:00:00';
-- cleanup
DELETE FROM CANCELLATION WHERE ReservationID = 13;
UPDATE RESERVATION SET ReservationStatus = 'Confirmed' WHERE ReservationID = 13;
PRINT '   (cleanup) reservation 13 restored to Confirmed.';
GO

PRINT '=== PROCEDURE + TRIGGER: cancel reservation 14 about 16 days before check-in (expect charge 0.00, status Cancelled) ===';
EXEC usp_RecordReservationCancellation
     @ReservationID = 14, @CancellationReason = 'Test: well before 48 hours', @CancellationDate = '2026-12-25T10:00:00';
DELETE FROM CANCELLATION WHERE ReservationID = 14;
UPDATE RESERVATION SET ReservationStatus = 'Pending' WHERE ReservationID = 14;
PRINT '   (cleanup) reservation 14 restored to Pending.';
GO

PRINT '=== BOUNDARY: reservation 12 cancelled exactly 48 hours before check-in 2026-12-20 14:00 (expect charge 0.00) ===';
EXEC usp_RecordReservationCancellation
     @ReservationID = 12, @CancellationReason = 'Test: exactly 48 hours', @CancellationDate = '2026-12-18T14:00:00';
DELETE FROM CANCELLATION WHERE ReservationID = 12;
UPDATE RESERVATION SET ReservationStatus = 'Confirmed' WHERE ReservationID = 12;
GO

PRINT '=== BOUNDARY: reservation 12 cancelled 47 hours 59 minutes before check-in (expect charge 500.00) ===';
EXEC usp_RecordReservationCancellation
     @ReservationID = 12, @CancellationReason = 'Test: 47h59m', @CancellationDate = '2026-12-18T14:01:00';
DELETE FROM CANCELLATION WHERE ReservationID = 12;
UPDATE RESERVATION SET ReservationStatus = 'Confirmed' WHERE ReservationID = 12;
PRINT '   (cleanup) reservation 12 restored to Confirmed.';
GO

PRINT '=== TRIGGER ALONE: a direct insert with a made-up charge of 999.00 is recalculated (expect charge 0.00 and status Cancelled) ===';
INSERT INTO CANCELLATION (ReservationID, CancellationDate, CancellationReason, CancellationCharge)
VALUES (14, '2026-12-25T10:00:00', 'Test: direct insert', 999.00);
SELECT c.CancellationID, c.ReservationID, c.CancellationCharge, r.ReservationStatus
FROM CANCELLATION c JOIN RESERVATION r ON r.ReservationID = c.ReservationID
WHERE c.ReservationID = 14;
DELETE FROM CANCELLATION WHERE ReservationID = 14;
UPDATE RESERVATION SET ReservationStatus = 'Pending' WHERE ReservationID = 14;
PRINT '   (cleanup) reservation 14 restored to Pending.';
GO


PRINT '';
PRINT 'MEMBER 4 - PROCEDURE REJECTION TESTS';
GO

PRINT '=== Reservation that does not exist (expect THROW 50001) ===';
BEGIN TRY
    EXEC usp_RecordReservationCancellation @ReservationID = 9999, @CancellationReason = 'Test';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== Reservation 2 is already cancelled (expect THROW 50002) ===';
BEGIN TRY
    EXEC usp_RecordReservationCancellation @ReservationID = 2, @CancellationReason = 'Test';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== Reservation 1 is Checked Out (expect THROW 50003) ===';
BEGIN TRY
    EXEC usp_RecordReservationCancellation @ReservationID = 1, @CancellationReason = 'Test';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== Reservation 4 is a no-show (Cancelled, no cancellation row) (expect THROW 50003) ===';
BEGIN TRY
    EXEC usp_RecordReservationCancellation @ReservationID = 4, @CancellationReason = 'Test';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO


PRINT '';
PRINT '=== FINAL CHECK: seed data restored (expect 4 cancellations; reservations 12 and 13 Confirmed, 14 Pending) ===';
SELECT (SELECT COUNT(*) FROM CANCELLATION) AS CancellationRows,
       (SELECT ReservationStatus FROM RESERVATION WHERE ReservationID = 12) AS Reservation12,
       (SELECT ReservationStatus FROM RESERVATION WHERE ReservationID = 13) AS Reservation13,
       (SELECT ReservationStatus FROM RESERVATION WHERE ReservationID = 14) AS Reservation14;
GO

PRINT 'All Member 4 tests complete.';
GO
