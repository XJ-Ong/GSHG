/*
 Member      : Member 1
 Item        : Stored Procedure
 Purpose     : Assign the first available physical room to a booked room line
 Business rule supported : "A room cannot be assigned to overlapping active stays"; maintenance blocks assignment;
                           "Accessible rooms can be requested but may only be assigned to guests when the room is available"
 Approach    : sp_AssignAvailableRoom(@ReservationRoomID) works in one transaction:
               1. read and lock the booked room line, and check that it can still be given a room,
               2. lock the row of the hotel, so that calls for the same hotel run one after another,
               3. find the lowest room number with no overlapping stay and no overlapping maintenance.
                  A guest who asked for an accessible room only gets an accessible room. Other guests get one
                  only when no ordinary room is free,
               4. save the room in RESERVATION_ROOM.RoomID and return the result.
               If any step fails, the whole transaction is rolled back and the error is passed to the caller.
 Justification : The hotel is locked BEFORE the search. A second clerk of the same hotel waits at step 2, then searches
                 and sees the first clerk's booking, so both cannot get the same room. Other hotels are not held up.
                 Keeping the search in the database means every application allocates rooms the same way.
                 trg_ValidateRoomAssignment remains as the safety net.
 Depends on  : RESERVATION_ROOM, RESERVATION, ROOM, ROOM_CATEGORY, HOTEL, ROOM_MAINTENANCE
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

        DECLARE @ReservationID INT, @HotelID INT, @CategoryID INT,
                @CheckIn DATE, @CheckOut DATE, @NeedAccessible BIT,
                @CurrentRoomID INT, @Status VARCHAR(20);

        -- 1. Read the booking line and lock it, so two sessions cannot work
        --    on the same line
        SELECT @ReservationID = rr.ReservationID, @HotelID = r.HotelID,
               @CategoryID = rr.RoomCategoryID,
               @CheckIn = rr.CheckInDate, @CheckOut = rr.CheckOutDate,
               @NeedAccessible = rr.RequiresAccessibleRoom,
               @CurrentRoomID = rr.RoomID, @Status = r.ReservationStatus
        FROM RESERVATION_ROOM rr WITH (UPDLOCK)
        JOIN RESERVATION r ON r.ReservationID = rr.ReservationID
        WHERE rr.ReservationRoomID = @ReservationRoomID;

        IF @ReservationID IS NULL
            THROW 51001, 'Invalid ReservationRoomID: record does not exist.', 1;
        IF @Status NOT IN ('Pending', 'Confirmed')
            THROW 51002,
                'Only Pending or Confirmed reservations can be given a room.',
                1;
        IF @CurrentRoomID IS NOT NULL
            THROW 51003,
                'This booked room already has a physical room assigned.',
                1;

        -- 2. Lock the row of the hotel. Another call for the same hotel waits
        --    here until this transaction ends, then searches the up-to-date
        --    data. Calls for other hotels do not have to wait.
        DECLARE @LockedHotelID INT;
        SELECT @LockedHotelID = HotelID
        FROM HOTEL WITH (UPDLOCK)
        WHERE HotelID = @HotelID;

        -- 3. Lowest room number that is free for the whole stay
        DECLARE @RoomID INT;

        SELECT TOP (1) @RoomID = rm.RoomID
        FROM ROOM rm
        WHERE rm.HotelID = @HotelID
          AND rm.RoomCategoryID = @CategoryID
          AND (@NeedAccessible = 0 OR rm.IsAccessible = 1)
          -- no overlapping stay (a cancelled one does not hold the room)
          AND NOT EXISTS (
                SELECT 1
                FROM RESERVATION_ROOM o
                JOIN RESERVATION ro ON ro.ReservationID = o.ReservationID
                WHERE o.RoomID = rm.RoomID
                  AND ro.ReservationStatus <> 'Cancelled'
                  AND o.CheckInDate < @CheckOut
                  AND ISNULL(CAST(o.ActualCheckOut AS DATE),
                             o.CheckOutDate) > @CheckIn)
          -- no overlapping maintenance (an overdue job still blocks the room)
          AND NOT EXISTS (
                SELECT 1
                FROM ROOM_MAINTENANCE m
                WHERE m.RoomID = rm.RoomID
                  AND m.MaintenanceStartDate < CAST(@CheckOut AS DATETIME2)
                  AND (m.ActualCompletionDate > CAST(@CheckIn AS DATETIME2)
                       OR (m.ActualCompletionDate IS NULL
                           AND (m.ExpectedCompletionDate
                                    > CAST(@CheckIn AS DATETIME2)
                                OR m.ExpectedCompletionDate < SYSDATETIME()))))
        ORDER BY rm.IsAccessible ASC,   -- keep accessible rooms for last
                 rm.RoomNumber ASC;

        IF @RoomID IS NULL
            THROW 51004,
                'No available room of the booked category for these dates.',
                1;

        -- 4. Save the room (this fires trg_ValidateRoomAssignment)
        UPDATE RESERVATION_ROOM
        SET RoomID = @RoomID
        WHERE ReservationRoomID = @ReservationRoomID;

        COMMIT TRANSACTION;

        SELECT rr.ReservationRoomID, rr.ReservationID, h.HotelName,
               rm.RoomNumber, rc.CategoryName, rr.CheckInDate,
               rr.CheckOutDate, rm.IsAccessible,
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
