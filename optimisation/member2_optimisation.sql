/*
 Member      : Member 2
 Item        : Optimisation Strategy
 Purpose     : Implement high-performance indexing and execution plan optimisations for Member 2 occupancy and guest demographic queries
 Business rule supported : High-performance retrieval for queries M2-Q1 through M2-Q7
 Approach    : Filtered indexes, composite covering indexes, and nonclustered indexes to eliminate table scans and optimize sort/join operators
 Justification : Room occupancy, date overlap calculations, accessible room filtering, and age classifications run on large volumes of transactional records and require selective index seeking
 Depends on  : ROOM, RESERVATION_ROOM, ROOM_OCCUPANT, GUEST, RESERVATION
*/

USE GSHG;
GO

-- Filtered indexes (and indexed views / computed-column indexes) require QUOTED_IDENTIFIER ON
-- and ANSI_NULLS ON at CREATE time. SSMS sets these by default, but sqlcmd and several drivers
-- default QUOTED_IDENTIFIER to OFF, which makes CREATE of the filtered index below fail with
-- Msg 1934. Setting it explicitly makes the script run correctly from any client.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- 1. Filtered Index for Accessible Rooms (Optimises M2-Q6)
-- Only indexes accessible rooms (IsAccessible = 1), minimizing index footprint and speeding up lookups
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_ROOM_IsAccessible_Filtered' AND object_id = OBJECT_ID('ROOM')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_ROOM_IsAccessible_Filtered
    ON ROOM (HotelID, RoomID)
    INCLUDE (RoomNumber, RoomCategoryID)
    WHERE IsAccessible = 1;
END
GO

-- 2. Composite Covering Index on Stay Dates (Optimises M2-Q5, M2-Q6, M2-Q7)
-- Supports range scans and overlap predicates on CheckInDate and CheckOutDate
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_ROOM_StayDates' AND object_id = OBJECT_ID('RESERVATION_ROOM')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_StayDates
    ON RESERVATION_ROOM (CheckInDate, CheckOutDate)
    INCLUDE (ReservationID, RoomID, RoomCategoryID, ActualCheckIn, ActualCheckOut);
END
GO

-- 3. Nonclustered Index on Guest Date of Birth (Optimises M2-Q2, M2-Q4, M2-Q5)
-- Accelerates age derivations and demographic categorization (Adult, Child, Infant)
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_GUEST_DateOfBirth' AND object_id = OBJECT_ID('GUEST')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_GUEST_DateOfBirth
    ON GUEST (DateOfBirth)
    INCLUDE (FirstName, LastName, Phone, Email);
END
GO

-- 4. Index on Room Occupants by Guest (Optimises M2-Q1, M2-Q2, M2-Q5, M2-Q6)
-- UQ_ROOM_OCCUPANT (ReservationRoomID, GuestID) already indexes the room-to-guest direction,
-- so this index covers the opposite direction (guest -> reservation rooms) used by M2-Q1.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_ROOM_OCCUPANT_Guest' AND object_id = OBJECT_ID('ROOM_OCCUPANT')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_ROOM_OCCUPANT_Guest
    ON ROOM_OCCUPANT (GuestID)
    INCLUDE (ReservationRoomID);
END
GO

-- 5. Index on Reservation Status (Optimises M2-Q1, M2-Q5, M2-Q7)
-- Efficiently isolates 'Checked Out' stays for guest frequency analysis and active stays for census queries
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_Status' AND object_id = OBJECT_ID('RESERVATION')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_Status
    ON RESERVATION (ReservationStatus)
    INCLUDE (GuestID, RatePlanID, ReservationDate);
END
GO
