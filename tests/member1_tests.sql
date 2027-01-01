/*
 Member      : Member 1
 Item        : Verification / test script (NOT part of the build)
 Purpose     : Show that the constraints, triggers and procedure enforce their rules.
               Every change is rolled back, so the seed data is left untouched.
 Depends on  : create_tables.sql + seed_data.sql loaded, then Member 1's constraint, trigger and procedure scripts
 Seed used   : Reservation 14 (Pending, hotel 1) holds room 1, 2027-01-10 to 2027-01-12.
               Reservation 17 (Checked In, hotel 2) holds room 5, 2026-12-28 to 2026-12-30.
               Reservation 7 (Cancelled, hotel 1) was booked in room 2, 2026-12-10 to 2026-12-12.
               Room 3 (hotel 1 Family) is under maintenance from 2026-12-23 to 2027-01-05.
               Room 8 (hotel 2 Suite) has a maintenance job that was due on 2026-11-25 and is still open.
*/

USE GSHG;
GO

PRINT 'MEMBER 1 - CONSTRAINT TESTS';
GO

PRINT '=== C1: check-out on the same day as check-in (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (14, NULL, 1, '2027-02-10', '2027-02-10', 100.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== C2: actual check-out recorded without an actual check-in (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    UPDATE RESERVATION_ROOM SET ActualCheckOut = '2026-12-23T11:00:00' WHERE ReservationRoomID = 13;
    PRINT '   UNEXPECTED: update succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== C3: a status that is not in the case study (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    UPDATE RESERVATION SET ReservationStatus = 'Confrmed' WHERE ReservationID = 12;
    PRINT '   UNEXPECTED: update succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO


PRINT '';
PRINT 'MEMBER 1 - TRIGGER TESTS';
GO

PRINT '=== T1: stay that overlaps reservation 14 in room 1 (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (12, 1, 1, '2027-01-11', '2027-01-13', 360.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== T2: check-in on the day reservation 14 checks out (expect SUCCESS) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (12, 1, 1, '2027-01-12', '2027-01-14', 360.00);
    PRINT '   OK: the check-out day can be sold again.';
END TRY
BEGIN CATCH
    PRINT '   UNEXPECTED BLOCK -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== T3: two overlapping stays saved by one INSERT (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (12, 1, 1, '2027-03-01', '2027-03-04', 540.00),
           (14, 1, 1, '2027-03-02', '2027-03-05', 540.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== T4: room 3 while it is under maintenance (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (12, 3, 3, '2026-12-28', '2026-12-30', 700.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== T5: room 8, whose maintenance is overdue and still open (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (13, 8, 4, '2027-02-10', '2027-02-13', 1350.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== T6: hotel 2 room on a hotel 1 reservation (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (12, 5, 1, '2027-03-01', '2027-03-03', 300.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== T7: guest leaves room 5 one day early, then the free night is sold (expect SUCCESS) ===';
BEGIN TRY
    BEGIN TRAN;
    UPDATE RESERVATION_ROOM SET ActualCheckOut = '2026-12-29T09:00:00' WHERE ReservationRoomID = 18;
    UPDATE RESERVATION SET ReservationStatus = 'Checked Out' WHERE ReservationID = 17;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (13, 5, 1, '2026-12-29', '2026-12-30', 160.00);
    PRINT '   OK: room 5 is free from the day the guest really left.';
END TRY
BEGIN CATCH
    PRINT '   UNEXPECTED BLOCK -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== T8: cancelled reservation 7 is brought back after its room was given away (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
    VALUES (12, 2, 2, '2026-12-10', '2026-12-12', 550.00);
    PRINT '   Room 2 given to reservation 12 (allowed, reservation 7 is cancelled).';
    UPDATE RESERVATION SET ReservationStatus = 'Confirmed' WHERE ReservationID = 7;
    PRINT '   UNEXPECTED: reservation 7 was brought back.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== T9: reservation 12 is moved to another hotel (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    UPDATE RESERVATION SET HotelID = 2 WHERE ReservationID = 12;
    PRINT '   UNEXPECTED: update succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== T10: the guest asked for an accessible room, but room 1 is not accessible (expect BLOCK) ===';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge, RequiresAccessibleRoom)
    VALUES (14, 1, 1, '2027-03-01', '2027-03-03', 360.00, 1);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO


PRINT '';
PRINT 'MEMBER 1 - STORED PROCEDURE TESTS';
GO

PRINT '=== P1: assign a room to a new Standard booking at hotel 1 (expect room 101) ===';
BEGIN TRAN;
INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
VALUES (14, NULL, 1, '2027-02-01', '2027-02-03', 360.00);
DECLARE @NewRR INT = SCOPE_IDENTITY();
EXEC sp_AssignAvailableRoom @ReservationRoomID = @NewRR;

PRINT '=== P2: second call for the same booking (expect error 51003) ===';
BEGIN TRY
    EXEC sp_AssignAvailableRoom @ReservationRoomID = @NewRR;
    PRINT '   UNEXPECTED: call succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + CAST(ERROR_NUMBER() AS VARCHAR(10)) + ': ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== P3: the only Standard room is already booked for these dates (expect error 51004) ===';
BEGIN TRAN;
INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
VALUES (12, NULL, 1, '2027-01-10', '2027-01-12', 360.00);
DECLARE @NewRR INT = SCOPE_IDENTITY();
BEGIN TRY
    EXEC sp_AssignAvailableRoom @ReservationRoomID = @NewRR;
    PRINT '   UNEXPECTED: call succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + CAST(ERROR_NUMBER() AS VARCHAR(10)) + ': ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== P4: accessible Standard room requested, but hotel 1 has none (expect error 51004) ===';
BEGIN TRAN;
INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge, RequiresAccessibleRoom)
VALUES (14, NULL, 1, '2027-02-01', '2027-02-03', 360.00, 1);
DECLARE @NewRR INT = SCOPE_IDENTITY();
BEGIN TRY
    EXEC sp_AssignAvailableRoom @ReservationRoomID = @NewRR;
    PRINT '   UNEXPECTED: call succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + CAST(ERROR_NUMBER() AS VARCHAR(10)) + ': ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== P5: booking on a cancelled reservation (expect error 51002) ===';
BEGIN TRAN;
INSERT INTO RESERVATION_ROOM (ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate, RoomCharge)
VALUES (7, NULL, 1, '2027-02-01', '2027-02-03', 360.00);
DECLARE @NewRR INT = SCOPE_IDENTITY();
BEGIN TRY
    EXEC sp_AssignAvailableRoom @ReservationRoomID = @NewRR;
    PRINT '   UNEXPECTED: call succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + CAST(ERROR_NUMBER() AS VARCHAR(10)) + ': ' + ERROR_MESSAGE();
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

PRINT '=== P6: a booking that does not exist (expect error 51001) ===';
BEGIN TRY
    EXEC sp_AssignAvailableRoom @ReservationRoomID = 999999;
    PRINT '   UNEXPECTED: call succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + CAST(ERROR_NUMBER() AS VARCHAR(10)) + ': ' + ERROR_MESSAGE();
END CATCH;
GO


PRINT '';
PRINT '=== FINAL CHECK: seed data unchanged (expect 24 booked rooms, 23 reservations, reservation 7 Cancelled, reservation 17 Checked In) ===';
SELECT (SELECT COUNT(*) FROM RESERVATION_ROOM) AS BookedRooms,
       (SELECT COUNT(*) FROM RESERVATION) AS Reservations,
       (SELECT ReservationStatus FROM RESERVATION WHERE ReservationID = 7) AS Reservation7,
       (SELECT ReservationStatus FROM RESERVATION WHERE ReservationID = 17) AS Reservation17;
GO

PRINT 'All Member 1 tests complete.';
GO
