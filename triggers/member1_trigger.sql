/*
 Member      : Member 1
 Item        : Trigger
 Purpose     : Validate every room allocation on RESERVATION_ROOM
 Business rule supported : "A room cannot be assigned to overlapping active stays";
                           "Rooms taken out of service for maintenance cannot be assigned during the maintenance period";
                           a reservation belongs to one hotel, so its room must be in that hotel
 Approach    : AFTER INSERT, UPDATE trigger. For every row that has a RoomID it checks
               (1) the room belongs to the reservation's hotel and to the booked category,
               (2) no other non-cancelled stay overlaps the same room,
               (3) no maintenance period overlaps the stay.
               The checks run only when RoomID, the dates or the booked category change, so later
               updates such as setting ActualCheckIn are not slowed down.
 Justification : These rules compare rows of several tables, so a CHECK constraint cannot express them.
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

    DECLARE @Relevant BIT = 0;
    IF UPDATE(RoomID) OR UPDATE(CheckInDate) OR UPDATE(CheckOutDate) OR UPDATE(RoomCategoryID)
        SET @Relevant = 1;
    IF @Relevant = 0
        RETURN;

    -- Only rows that have a physical room, on a reservation that is not cancelled
    -- (a cancelled reservation no longer holds the room)
    SELECT i.ReservationRoomID, i.ReservationID, i.RoomID, i.RoomCategoryID, i.CheckInDate, i.CheckOutDate, r.HotelID
    INTO #Rows
    FROM inserted i
    JOIN RESERVATION r ON r.ReservationID = i.ReservationID
    WHERE i.RoomID IS NOT NULL
      AND r.ReservationStatus <> 'Cancelled';

    -- 1. Room must belong to the reservation's hotel and to the booked category
    IF EXISTS (
        SELECT 1
        FROM #Rows x
        JOIN ROOM rm ON rm.RoomID = x.RoomID
        WHERE rm.HotelID <> x.HotelID
           OR rm.RoomCategoryID <> x.RoomCategoryID
    )
    BEGIN
        RAISERROR ('Room assignment rejected: the room must be in the reservation''s hotel and in the booked room category.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 2. No overlapping active stay on the same room
    IF EXISTS (
        SELECT 1
        FROM #Rows x
        JOIN RESERVATION_ROOM o ON o.RoomID = x.RoomID
                               AND o.ReservationRoomID <> x.ReservationRoomID
        JOIN RESERVATION ro ON ro.ReservationID = o.ReservationID
        WHERE ro.ReservationStatus <> 'Cancelled'
          AND o.CheckInDate  < x.CheckOutDate
          AND o.CheckOutDate > x.CheckInDate
    )
    BEGIN
        RAISERROR ('Room assignment rejected: the room already has an active stay that overlaps these dates.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 3. No overlapping maintenance period (use the actual end if known, otherwise the expected end)
    IF EXISTS (
        SELECT 1
        FROM #Rows x
        JOIN ROOM_MAINTENANCE m ON m.RoomID = x.RoomID
        WHERE m.MaintenanceStartDate < CAST(x.CheckOutDate AS DATETIME2)
          AND ISNULL(m.ActualCompletionDate, m.ExpectedCompletionDate) > CAST(x.CheckInDate AS DATETIME2)
    )
    BEGIN
        RAISERROR ('Room assignment rejected: the room is under maintenance during these dates.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO
