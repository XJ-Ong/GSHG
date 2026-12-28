/*
 Member      : Member 2
 Item        : Optimisation Strategy
 Purpose     : Speed up the occupancy and guest demographic queries (M2-Q1 to M2-Q7)
 Business rule supported : High-performance retrieval for queries M2-Q1 through M2-Q7
 Approach    : Covering nonclustered indexes. Each index lists the columns its query reads in INCLUDE,
               so SQL Server answers from the index alone and never goes back to the table (no key lookups).
 Justification : The occupancy, date-overlap and age-classification queries read only a few columns from
                 large transactional tables. A covering index holds exactly those columns, so the query is
                 answered by an index seek or a narrow index scan instead of a full table scan plus lookups.
 Depends on  : RESERVATION_ROOM, ROOM_OCCUPANT, GUEST, RESERVATION
*/

USE GSHG;
GO

-- 1. Covering index on stay dates (Optimises M2-Q5, M2-Q6, M2-Q7)
-- Supports range scans and overlap predicates on CheckInDate and CheckOutDate;
-- every other column the queries read is in INCLUDE.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_ROOM_StayDates' AND object_id = OBJECT_ID('dbo.RESERVATION_ROOM')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_StayDates
    ON dbo.RESERVATION_ROOM (CheckInDate, CheckOutDate)
    INCLUDE (ReservationID, RoomID, RoomCategoryID, ActualCheckIn, ActualCheckOut);
END
GO

-- 2. Covering index on guest date of birth (Optimises M2-Q2, M2-Q4, M2-Q5)
-- Age derivation and the Adult / Child / Infant classification read DateOfBirth plus the guest name
-- and contact columns, all of which are held in the index.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_GUEST_DateOfBirth' AND object_id = OBJECT_ID('dbo.GUEST')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_GUEST_DateOfBirth
    ON dbo.GUEST (DateOfBirth)
    INCLUDE (FirstName, LastName, Phone, Email);
END
GO

-- 3. Covering index on room occupants by guest (Optimises M2-Q1, M2-Q2, M2-Q5, M2-Q6)
-- UQ_ROOM_OCCUPANT (ReservationRoomID, GuestID) already indexes the room-to-guest direction,
-- so this index covers the opposite direction (guest -> reservation rooms) used by M2-Q1.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_ROOM_OCCUPANT_Guest' AND object_id = OBJECT_ID('dbo.ROOM_OCCUPANT')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_ROOM_OCCUPANT_Guest
    ON dbo.ROOM_OCCUPANT (GuestID)
    INCLUDE (ReservationRoomID);
END
GO

-- 4. Covering index on reservation status (Optimises M2-Q1, M2-Q5, M2-Q7)
-- Isolates 'Checked Out' stays for guest frequency analysis and active stays for census queries;
-- GuestID, RatePlanID and ReservationDate are included so no lookup into RESERVATION is needed.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_Status' AND object_id = OBJECT_ID('dbo.RESERVATION')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_Status
    ON dbo.RESERVATION (ReservationStatus)
    INCLUDE (GuestID, RatePlanID, ReservationDate);
END
GO
