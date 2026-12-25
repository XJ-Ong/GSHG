/*
 Member      : Member 3
 Item        : Trigger
 Purpose     : A reservation may only buy services offered by its own hotel
 Business rule supported : "Hotels offer optional services" - each hotel has its own service list and prices
 Approach    : AFTER INSERT, UPDATE trigger on RESERVATION_SERVICE. It rejects a purchase when
               (1) the HOTEL_SERVICE belongs to a different hotel than the reservation,
               (2) the hotel service is switched off (IsActive = 0) for a new purchase, or
               (3) the optional ReservationRoomID belongs to a different reservation.
 Justification : These rules join three tables (RESERVATION_SERVICE, HOTEL_SERVICE, RESERVATION),
                 which a CHECK constraint or a foreign key cannot do.
 Depends on  : RESERVATION_SERVICE, HOTEL_SERVICE, RESERVATION, RESERVATION_ROOM
*/

USE GSHG;
GO

CREATE OR ALTER TRIGGER trg_ValidateReservationService
ON RESERVATION_SERVICE
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- 1. Service must be offered by the reservation's hotel
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN RESERVATION r ON r.ReservationID = i.ReservationID
        JOIN HOTEL_SERVICE hs ON hs.HotelServiceID = i.HotelServiceID
        WHERE hs.HotelID <> r.HotelID
    )
    BEGIN
        RAISERROR ('Service purchase rejected: the service is offered by a different hotel than the reservation''s hotel.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 2. A switched-off service cannot be newly purchased (existing rows are not re-checked on update)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN HOTEL_SERVICE hs ON hs.HotelServiceID = i.HotelServiceID
        WHERE hs.IsActive = 0
          AND NOT EXISTS (SELECT 1 FROM deleted d WHERE d.ReservationServiceID = i.ReservationServiceID)
    )
    BEGIN
        RAISERROR ('Service purchase rejected: this hotel service is not active.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 3. If the purchase is linked to a booked room, that room must belong to the same reservation
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN RESERVATION_ROOM rr ON rr.ReservationRoomID = i.ReservationRoomID
        WHERE i.ReservationRoomID IS NOT NULL
          AND rr.ReservationID <> i.ReservationID
    )
    BEGIN
        RAISERROR ('Service purchase rejected: the booked room belongs to a different reservation.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO
