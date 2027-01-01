/*
 Member      : Member 1
 Item        : Trigger
 Purpose     : Validate every room allocation, so a room is never double-booked
 Business rule supported : "A room cannot be assigned to overlapping active stays";
                           "Rooms taken out of service for maintenance cannot be assigned to reservations during the maintenance period";
                           accessible rooms can be requested; guests may change their dates or category, but not the hotel
 Approach    : Trigger 1, trg_ValidateRoomAssignment (RESERVATION_ROOM, AFTER INSERT, UPDATE).
               For every saved row that has a RoomID it checks
               (1) the room fits the booking: same hotel, booked category, and accessible if the guest asked for it,
               (2) no other non-cancelled stay overlaps in the same room,
               (3) no maintenance period overlaps the stay.
               It joins the whole "inserted" table, so a statement that saves many rows is fully checked.
               Trigger 2, trg_ValidateReservationChange (RESERVATION, AFTER UPDATE).
               It refuses to move a reservation to another hotel, because its rooms, its services (Member 3) and the
               HotelID copies in CANCELLATION and NO_SHOW (Member 4) belong to the first hotel.
               When a cancelled reservation is brought back, it saves the same RoomID again. That fires trigger 1,
               so the two triggers do not need two copies of the checks.
 When a room becomes free :
               A stay holds the room until the day the guest really left, or the planned check-out date if the guest
               has not left yet. Maintenance holds the room until it is completed. If it is not completed, the
               expected date is used, and once that date has passed the room stays blocked until the job is closed.
 Justification : These rules compare rows of several tables, so a CHECK constraint cannot express them.
                 A trigger also covers inserts and updates that do not go through sp_AssignAvailableRoom.
 Depends on  : RESERVATION_ROOM, RESERVATION, ROOM, ROOM_MAINTENANCE
*/

USE GSHG;
GO

CREATE OR ALTER TRIGGER trg_ValidateRoomAssignment
ON RESERVATION_ROOM
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Other updates need no check. An actual check-in or check-out has already
    -- happened, so recording it is never refused.
    IF NOT (UPDATE(RoomID) OR UPDATE(CheckInDate) OR UPDATE(CheckOutDate)
            OR UPDATE(RoomCategoryID) OR UPDATE(ReservationID)
            OR UPDATE(RequiresAccessibleRoom))
        RETURN;

    -- Rows to check: a physical room is assigned and the reservation is not
    -- cancelled (a cancelled reservation no longer holds the room).
    -- StayEnd = the day the guest really left, or the planned check-out date
    -- if the guest has not left yet.
    SELECT i.ReservationRoomID, i.RoomID, i.RoomCategoryID, r.HotelID,
           i.RequiresAccessibleRoom,
           i.CheckInDate AS StayStart,
           ISNULL(CAST(i.ActualCheckOut AS DATE), i.CheckOutDate) AS StayEnd
    INTO #Rows
    FROM inserted i
    JOIN RESERVATION r ON r.ReservationID = i.ReservationID
    WHERE i.RoomID IS NOT NULL
      AND r.ReservationStatus <> 'Cancelled';

    -- 1. The room must fit the booking: same hotel, booked category, and
    --    accessible if the guest asked for it
    IF EXISTS (
        SELECT 1
        FROM #Rows x
        JOIN ROOM rm ON rm.RoomID = x.RoomID
        WHERE rm.HotelID <> x.HotelID
           OR rm.RoomCategoryID <> x.RoomCategoryID
           OR (x.RequiresAccessibleRoom = 1 AND rm.IsAccessible = 0)
    )
    BEGIN
        RAISERROR ('Room assignment rejected: the room must be in the reservation''s hotel and booked category, and accessible if requested.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 2. No overlapping stay in the same room
    --    (two stays overlap when each one starts before the other one ends)
    IF EXISTS (
        SELECT 1
        FROM #Rows x
        JOIN RESERVATION_ROOM o ON o.RoomID = x.RoomID
                               AND o.ReservationRoomID <> x.ReservationRoomID
        JOIN RESERVATION ro ON ro.ReservationID = o.ReservationID
        WHERE ro.ReservationStatus <> 'Cancelled'
          AND o.CheckInDate < x.StayEnd
          AND ISNULL(CAST(o.ActualCheckOut AS DATE),
                     o.CheckOutDate) > x.StayStart
    )
    BEGIN
        RAISERROR ('Room assignment rejected: the room already has an active stay that overlaps these dates.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 3. No overlapping maintenance period
    IF EXISTS (
        SELECT 1
        FROM #Rows x
        JOIN ROOM_MAINTENANCE m ON m.RoomID = x.RoomID
        WHERE m.MaintenanceStartDate < CAST(x.StayEnd AS DATETIME2)
          -- finished after the stay starts ...
          AND (m.ActualCompletionDate > CAST(x.StayStart AS DATETIME2)
               -- ... or still open: until the expected date, longer if overdue
               OR (m.ActualCompletionDate IS NULL
                   AND (m.ExpectedCompletionDate
                            > CAST(x.StayStart AS DATETIME2)
                        OR m.ExpectedCompletionDate < SYSDATETIME())))
    )
    BEGIN
        RAISERROR ('Room assignment rejected: the room is under maintenance during these dates.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

-- Earlier name of trigger 2
DROP TRIGGER IF EXISTS trg_RecheckRoomsOnReservationChange;
GO

CREATE OR ALTER TRIGGER trg_ValidateReservationChange
ON RESERVATION
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT (UPDATE(ReservationStatus) OR UPDATE(HotelID))
        RETURN;

    -- 1. A reservation stays at the hotel where it was booked
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.ReservationID = i.ReservationID
        WHERE i.HotelID <> d.HotelID
    )
    BEGIN
        RAISERROR ('Reservation change rejected: a reservation cannot be moved to another hotel.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 2. A cancelled reservation is brought back. Saving the same RoomID again
    --    fires trg_ValidateRoomAssignment. If one of its checks fails, the
    --    change to RESERVATION is rolled back as well.
    UPDATE rr
    SET RoomID = rr.RoomID
    FROM RESERVATION_ROOM rr
    JOIN inserted i ON i.ReservationID = rr.ReservationID
    JOIN deleted  d ON d.ReservationID = i.ReservationID
    WHERE rr.RoomID IS NOT NULL
      AND d.ReservationStatus = 'Cancelled'
      AND i.ReservationStatus <> 'Cancelled';
END;
GO
