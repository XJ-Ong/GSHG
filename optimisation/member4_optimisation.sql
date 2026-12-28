/*
 Member      : Member 4
 Item        : Optimisation Strategy
 Purpose     : Remove the RESERVATION join from the cancellation and no-show reports (M4-Q4, M4-Q5)
 Approach    : Duplicating a foreign key in a 1:* relationship to reduce joins (W10 denormalisation technique).
               HotelID is copied from RESERVATION into CANCELLATION and NO_SHOW.
 Justification : A hotel report on cancellations or no-shows needs the hotel, but CANCELLATION and NO_SHOW only
                 reference the reservation, so every hotel report had to join CANCELLATION -> RESERVATION -> HOTEL.
                 With HotelID stored in the child table the join becomes CANCELLATION -> HOTEL, one join fewer.
                 This is a deliberate departure from 3NF (HotelID depends on ReservationID, not on the key of
                 CANCELLATION), so it has to be kept consistent. Two AFTER INSERT triggers fill HotelID from
                 RESERVATION, and a hotel cannot change on an existing reservation, so the copy cannot go stale.
                 Trade-off: extra column and FK per table, one small trigger per table, slightly slower inserts.
 Depends on  : CANCELLATION, NO_SHOW, RESERVATION, HOTEL
*/

USE GSHG;
GO

-- 1. Clean-up: remove the four indexes of the earlier index-only version
DROP INDEX IF EXISTS IX_CANCELLATION_Date_Reservation ON dbo.CANCELLATION;
DROP INDEX IF EXISTS IX_RESERVATION_CHANGE_Date       ON dbo.RESERVATION_CHANGE;
DROP INDEX IF EXISTS IX_NO_SHOW_Date_Reservation      ON dbo.NO_SHOW;
DROP INDEX IF EXISTS IX_RESERVATION_Guest             ON dbo.RESERVATION;
GO

-- 2. Add the duplicated foreign key columns
IF COL_LENGTH('dbo.CANCELLATION', 'HotelID') IS NULL
    ALTER TABLE dbo.CANCELLATION ADD HotelID INT NULL;
GO
IF COL_LENGTH('dbo.NO_SHOW', 'HotelID') IS NULL
    ALTER TABLE dbo.NO_SHOW ADD HotelID INT NULL;
GO

-- 3. Fill the existing rows from RESERVATION
UPDATE C SET C.HotelID = R.HotelID
FROM dbo.CANCELLATION AS C
JOIN dbo.RESERVATION AS R ON R.ReservationID = C.ReservationID
WHERE C.HotelID IS NULL;

UPDATE NS SET NS.HotelID = R.HotelID
FROM dbo.NO_SHOW AS NS
JOIN dbo.RESERVATION AS R ON R.ReservationID = NS.ReservationID
WHERE NS.HotelID IS NULL;
GO

-- 4. Foreign keys to HOTEL
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_CANCELLATION_HOTEL')
    ALTER TABLE dbo.CANCELLATION
    ADD CONSTRAINT FK_CANCELLATION_HOTEL FOREIGN KEY (HotelID) REFERENCES dbo.HOTEL(HotelID);
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_NO_SHOW_HOTEL')
    ALTER TABLE dbo.NO_SHOW
    ADD CONSTRAINT FK_NO_SHOW_HOTEL FOREIGN KEY (HotelID) REFERENCES dbo.HOTEL(HotelID);
GO

-- 5. Keep the copy consistent: fill HotelID automatically on every new row
CREATE OR ALTER TRIGGER dbo.trg_CancellationSetHotel
ON dbo.CANCELLATION
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE C SET C.HotelID = R.HotelID
    FROM dbo.CANCELLATION AS C
    JOIN inserted AS I ON I.CancellationID = C.CancellationID
    JOIN dbo.RESERVATION AS R ON R.ReservationID = C.ReservationID;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_NoShowSetHotel
ON dbo.NO_SHOW
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE NS SET NS.HotelID = R.HotelID
    FROM dbo.NO_SHOW AS NS
    JOIN inserted AS I ON I.NoShowID = NS.NoShowID
    JOIN dbo.RESERVATION AS R ON R.ReservationID = NS.ReservationID;
END;
GO

-- 6. Check: the copy must match RESERVATION for every row (expect 0 and 0)
SELECT
    (SELECT COUNT(*) FROM dbo.CANCELLATION C JOIN dbo.RESERVATION R ON R.ReservationID = C.ReservationID
      WHERE ISNULL(C.HotelID, -1) <> R.HotelID)  AS CancellationMismatches,
    (SELECT COUNT(*) FROM dbo.NO_SHOW NS JOIN dbo.RESERVATION R ON R.ReservationID = NS.ReservationID
      WHERE ISNULL(NS.HotelID, -1) <> R.HotelID) AS NoShowMismatches;
GO
