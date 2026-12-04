
USE GSHG;
GO

/* ==========================================
   MEMBER 4 - OPTIMISATION
   Non-clustered indexes
   ========================================== */

-- Index 1:
-- Supports searches involving cancellation dates
-- and joins using ReservationID.

CREATE NONCLUSTERED INDEX IX_CANCELLATION_Date_Reservation
ON CANCELLATION (CancellationDate, ReservationID)
INCLUDE (CancellationCharge);
GO


-- Index 2:
-- Supports searches for reservation changes
-- within a specified month or date range.

CREATE NONCLUSTERED INDEX IX_RESERVATION_CHANGE_Date
ON RESERVATION_CHANGE (ChangeDate, ReservationRoomID)
INCLUDE (
    OriginalCheckInDate,
    OriginalCheckOutDate,
    NewCheckInDate,
    NewCheckOutDate,
    PriceDifference
);
GO


-- Index 3:
-- Supports no-show date filtering and
-- joins through ReservationRoomID.

CREATE NONCLUSTERED INDEX IX_NO_SHOW_Date_ReservationRoom
ON NO_SHOW (NoShowDate, ReservationRoomID)
INCLUDE (NoShowCharge);
GO


-- Index 4:
-- Supports joins between reservations and their guests.

CREATE NONCLUSTERED INDEX IX_RESERVATION_Guest
ON RESERVATION (GuestID, ReservationID)
INCLUDE (HotelID, ReservationDate, ReservationStatus);
GO
