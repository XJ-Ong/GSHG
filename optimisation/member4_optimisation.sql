
USE GSHG;
GO

/* ==========================================
   MEMBER 4 - OPTIMISATION
   Non-clustered indexes
   ========================================== */

-- Index 1:
-- Supports searches involving cancellation dates
-- and joins using ReservationID.

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_CANCELLATION_Date_Reservation' AND object_id = OBJECT_ID('CANCELLATION'))
BEGIN
CREATE NONCLUSTERED INDEX IX_CANCELLATION_Date_Reservation
ON CANCELLATION (CancellationDate, ReservationID)
INCLUDE (CancellationCharge);
END
GO


-- Index 2:
-- Supports searches for reservation changes
-- within a specified month or date range.

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_CHANGE_Date' AND object_id = OBJECT_ID('RESERVATION_CHANGE'))
BEGIN
CREATE NONCLUSTERED INDEX IX_RESERVATION_CHANGE_Date
ON RESERVATION_CHANGE (ChangeDate, ReservationRoomID)
INCLUDE (
    OriginalCheckInDate,
    OriginalCheckOutDate,
    NewCheckInDate,
    NewCheckOutDate,
    PriceDifference
);
END
GO


-- Index 3:
-- Supports no-show date filtering and joins through ReservationID
-- (NO_SHOW is per reservation; it has no ReservationRoomID column).

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_NO_SHOW_Date_Reservation' AND object_id = OBJECT_ID('NO_SHOW'))
BEGIN
CREATE NONCLUSTERED INDEX IX_NO_SHOW_Date_Reservation
ON NO_SHOW (NoShowDate, ReservationID)
INCLUDE (NoShowCharge);
END
GO


-- Index 4:
-- Supports joins between reservations and their guests.

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_Guest' AND object_id = OBJECT_ID('RESERVATION'))
BEGIN
CREATE NONCLUSTERED INDEX IX_RESERVATION_Guest
ON RESERVATION (GuestID, ReservationID)
INCLUDE (HotelID, ReservationDate, ReservationStatus);
END
GO
