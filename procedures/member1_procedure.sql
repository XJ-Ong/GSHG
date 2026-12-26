 /*
 Member      : Member 1
 Item        : Stored Procedure
 Purpose     : Assign the first available physical room to a booked room line
 Business rule supported : A room cannot be assigned to overlapping active stays; maintenance blocks assignment;
                           accessible rooms are given only to guests who asked for one
 Approach    : sp_AssignAvailableRoom(@ReservationRoomID) finds the lowest room number in the reservation's hotel
               and booked category that has no overlapping non-cancelled stay and no overlapping maintenance,
               prefers an accessible room when the guest requested one, and updates RESERVATION_ROOM.RoomID.
               The search and the update are in one transaction with UPDLOCK/HOLDLOCK so two sessions cannot
               pick the same room at the same time.
 Justification : Centralises the allocation logic in the database so every application allocates rooms the same way.
               trg_ValidateRoomAssignment remains as the safety net.
 Depends on  : RESERVATION_ROOM, RESERVATION, ROOM, ROOM_MAINTENANCE
*/

USE GSHG;
GO

CREATE OR ALTER PROCEDURE sp_AssignAvailableRoom
    @ReservationRoomID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @ReservationID INT, @HotelID INT, @CategoryID INT, @CheckIn DATE, @CheckOut DATE,
                @NeedAccessible BIT, @CurrentRoomID INT, @Status VARCHAR(20);

        SELECT @ReservationID = rr.ReservationID, @HotelID = r.HotelID, @CategoryID = rr.RoomCategoryID,
               @CheckIn = rr.CheckInDate, @CheckOut = rr.CheckOutDate,
               @NeedAccessible = rr.RequiresAccessibleRoom, @CurrentRoomID = rr.RoomID,
               @Status = r.ReservationStatus
        FROM RESERVATION_ROOM rr
        JOIN RESERVATION r ON r.ReservationID = rr.ReservationID
        WHERE rr.ReservationRoomID = @ReservationRoomID;

        IF @ReservationID IS NULL
            THROW 51001, 'Invalid ReservationRoomID: record does not exist.', 1;
        IF @Status NOT IN ('Pending', 'Confirmed')
            THROW 51002, 'Only Pending or Confirmed reservations can be given a room.', 1;
        IF @CurrentRoomID IS NOT NULL
            THROW 51003, 'This booked room already has a physical room assigned.', 1;

        DECLARE @RoomID INT;

        SELECT TOP (1) @RoomID = rm.RoomID
        FROM ROOM rm WITH (UPDLOCK, HOLDLOCK)
        WHERE rm.HotelID = @HotelID
          AND rm.RoomCategoryID = @CategoryID
          AND (@NeedAccessible = 0 OR rm.IsAccessible = 1)
          AND NOT EXISTS (   -- no overlapping active stay
                SELECT 1
                FROM RESERVATION_ROOM o
                JOIN RESERVATION ro ON ro.ReservationID = o.ReservationID
                WHERE o.RoomID = rm.RoomID
                  AND o.ReservationRoomID <> @ReservationRoomID
                  AND ro.ReservationStatus <> 'Cancelled'
                  AND o.CheckInDate  < @CheckOut
                  AND o.CheckOutDate > @CheckIn)
          AND NOT EXISTS (   -- no overlapping maintenance
                SELECT 1
                FROM ROOM_MAINTENANCE m
                WHERE m.RoomID = rm.RoomID
                  AND m.MaintenanceStartDate < CAST(@CheckOut AS DATETIME2)
                  AND ISNULL(m.ActualCompletionDate, m.ExpectedCompletionDate) > CAST(@CheckIn AS DATETIME2))
        ORDER BY rm.IsAccessible ASC,   -- keep accessible rooms free for guests who need them
                 rm.RoomNumber ASC;

        -- If an accessible room was required, the filter above already limits to accessible rooms.
        IF @RoomID IS NULL
            THROW 51004, 'No available room of the booked category for these dates.', 1;

        UPDATE RESERVATION_ROOM SET RoomID = @RoomID WHERE ReservationRoomID = @ReservationRoomID;

        COMMIT TRANSACTION;

        SELECT rr.ReservationRoomID, rr.ReservationID, h.HotelName, rm.RoomNumber, rc.CategoryName,
               rr.CheckInDate, rr.CheckOutDate, rm.IsAccessible,
               'Room assigned successfully.' AS StatusMessage
        FROM RESERVATION_ROOM rr
        JOIN ROOM rm ON rm.RoomID = rr.RoomID
        JOIN HOTEL h ON h.HotelID = rm.HotelID
        JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rm.RoomCategoryID
        WHERE rr.ReservationRoomID = @ReservationRoomID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
