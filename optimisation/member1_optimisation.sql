/*
 Member      : Member 1
 Item        : Optimisation Strategy
 Purpose     : Speed up the room-availability and overlap searches (M1-Q1, M1-Q4, M1-Q6, trg_ValidateRoomAssignment,
               sp_AssignAvailableRoom)
 Approach    : Composite range index on the physical room plus the stay dates, filtered to rows that have a room,
               and a composite index on RESERVATION for hotel + status lookups.
 Justification : The availability test asks "does this room have a stay that overlaps [in, out)?". Seeking on
               (RoomID, CheckInDate, CheckOutDate) answers that for one room without scanning the table.
               The filter keeps unassigned bookings (RoomID IS NULL) out of the index.
               Reservation lookups by hotel and status (Q2, Q5, Q6) use the second index.
 Depends on  : RESERVATION_ROOM, RESERVATION
*/

USE GSHG;
GO

-- Required for filtered indexes (see Member 2's optimisation script)
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- 1. Overlap search per room (filtered: only rows with an assigned room)
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_ROOM_Room_StayDates' AND object_id = OBJECT_ID('dbo.RESERVATION_ROOM')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_Room_StayDates
    ON dbo.RESERVATION_ROOM (RoomID, CheckInDate, CheckOutDate)
    INCLUDE (ReservationID, RoomCategoryID)
    WHERE RoomID IS NOT NULL;
END
GO

-- 2. Hotel + status lookups for confirmed-reservation reports
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_Hotel_Status' AND object_id = OBJECT_ID('dbo.RESERVATION')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_Hotel_Status
    ON dbo.RESERVATION (HotelID, ReservationStatus)
    INCLUDE (GuestID, ReservationDate);
END
GO

-- 3. Maintenance overlap per room
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_ROOM_MAINTENANCE_Room_Dates' AND object_id = OBJECT_ID('dbo.ROOM_MAINTENANCE')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_ROOM_MAINTENANCE_Room_Dates
    ON dbo.ROOM_MAINTENANCE (RoomID, MaintenanceStartDate)
    INCLUDE (ExpectedCompletionDate, ActualCompletionDate);
END
GO
