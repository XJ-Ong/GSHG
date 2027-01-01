/*
 Member      : Member 1
 Item        : Optimisation Strategy
 Purpose     : Speed up the room-availability search and the confirmed-reservation reports
               (M1-Q1, M1-Q2, M1-Q5, trg_ValidateRoomAssignment, sp_AssignAvailableRoom)
 Approach    : Filtered composite indexes. "Composite" means the index key has several columns, in the order the
               query searches them. "Filtered" means a WHERE clause keeps only the rows these queries can ever need.
 Justification : RESERVATION and RESERVATION_ROOM keep every past stay, so they grow for as long as the hotels run.
                 The front desk works with the small part that is still open. An index on that part stays small and
                 is quick to read.
                 Trade-off: each index takes space and adds a little work to inserts and updates, and SQL Server
                 can use a filtered index only when the query shows that it does not need the rows left out.
 Evidence    : tests/member1_benchmark.sql, 200,000 reservations. Pages read without and with the indexes:
               M1-Q1 71,783 -> 857, trigger overlap check 1,446 -> 3, M1-Q2 3,185 -> 682, M1-Q5 19,514 -> about 17,050.
               The filter itself halves M1-Q2: the same indexes without a filter need 1,392 pages.
               On the small seed data every table fits on one or two pages, so there is no visible difference there.
 Depends on  : RESERVATION_ROOM, RESERVATION
*/

USE GSHG;
GO

-- Required for filtered indexes
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- 0. Clean-up: remove the two unfiltered indexes of the earlier version
DROP INDEX IF EXISTS IX_RESERVATION_Hotel_Status    ON dbo.RESERVATION;
DROP INDEX IF EXISTS IX_ROOM_MAINTENANCE_Room_Dates ON dbo.ROOM_MAINTENANCE;
GO

-- 1. Overlap search for one room (M1-Q1, the trigger and the procedure)
--    Key: find the room first, then its stays that start before the requested
--    check-out.
--    Filter: a booking with no room yet cannot clash with another stay, so it
--    is left out.
DROP INDEX IF EXISTS IX_RESERVATION_ROOM_Room_StayDates
    ON dbo.RESERVATION_ROOM;
GO
CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_Room_StayDates
ON dbo.RESERVATION_ROOM (RoomID, CheckInDate, CheckOutDate)
INCLUDE (ReservationID, ActualCheckOut)
WHERE RoomID IS NOT NULL;
GO

-- 2. Confirmed reservations of one hotel (M1-Q2, M1-Q5)
--    Filter: only confirmed reservations. Completed and cancelled ones, the
--    large majority over time, are left out.
DROP INDEX IF EXISTS IX_RESERVATION_Hotel_Confirmed ON dbo.RESERVATION;
GO
CREATE NONCLUSTERED INDEX IX_RESERVATION_Hotel_Confirmed
ON dbo.RESERVATION (HotelID, ReservationID)
INCLUDE (GuestID)
WHERE ReservationStatus = 'Confirmed';
GO

-- 3. Booked rooms of those reservations (M1-Q2, M1-Q5)
--    Filter: only lines with no actual check-out, so every completed stay is
--    left out. ActualCheckOut is also in INCLUDE, because SQL Server did not use
--    this index in the benchmark until the filtered column was stored in it.
DROP INDEX IF EXISTS IX_RESERVATION_ROOM_Open_Reservation
    ON dbo.RESERVATION_ROOM;
GO
CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_Open_Reservation
ON dbo.RESERVATION_ROOM (ReservationID, RoomCategoryID)
INCLUDE (CheckInDate, CheckOutDate, ActualCheckOut)
WHERE ActualCheckOut IS NULL;
GO
