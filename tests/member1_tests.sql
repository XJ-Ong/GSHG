/*
 Member      : Member 1
 Item        : Verification / test script (NOT part of the build)
 Purpose     : Show that the constraints, trigger and procedure enforce their rules.
               Every change is rolled back or deleted, so the seed data is left untouched.
 Depends on  : create_tables.sql + seed_data.sql loaded, then Member 1's constraint, trigger and procedure scripts
*/

USE GSHG;
GO

PRINT '=== CONSTRAINT 1: CheckOutDate must be after CheckInDate (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (14, NULL, 1, '2027-02-10', '2027-02-10', 100.00);
    PRINT '   UNEXPECTED: insert succeeded.';
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== TRIGGER: overlapping stay on room 1 (hotel 1 Standard) (expect ROLLBACK) ===';
-- Room 1 already has reservation 14 (RR15) from 2027-01-10 to 2027-01-12.
BEGIN TRY
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (12, 1, 1, '2027-01-11', '2027-01-13', 360.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== TRIGGER: room under maintenance (expect ROLLBACK) ===';
-- Room 8 (hotel 2 Suite) is in maintenance from 2026-11-20 and still open.
BEGIN TRY
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (13, 8, 4, '2026-11-22', '2026-11-24', 900.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== TRIGGER: room from another hotel (expect ROLLBACK) ===';
-- Reservation 12 is at hotel 1 but room 5 belongs to hotel 2.
BEGIN TRY
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (12, 5, 1, '2027-03-01', '2027-03-03', 300.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== PROCEDURE: sp_AssignAvailableRoom (expect room 101 assigned) ===';
-- Create a booked room with no physical room yet (reservation 14, Pending, hotel 1, Standard).
INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
VALUES (14, NULL, 1, '2027-02-01', '2027-02-03', 360.00);
DECLARE @NewRR INT = SCOPE_IDENTITY();
EXEC sp_AssignAvailableRoom @ReservationRoomID = @NewRR;

PRINT '=== PROCEDURE: second call on the same booked room (expect THROW 51003) ===';
BEGIN TRY
    EXEC sp_AssignAvailableRoom @ReservationRoomID = @NewRR;
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;

-- Cleanup so the seed data is left untouched.
DELETE FROM RESERVATION_ROOM WHERE ReservationRoomID = @NewRR;
PRINT '   (cleanup) test booked room removed.';
GO

PRINT 'All Member 1 tests complete. Seed data unchanged.';
GO
