
USE GSHG;
GO

/* ==========================================
   MEMBER 4 - TRIGGER
   Automatically calculate cancellation charge
   and update reservation status
   ========================================== */

CREATE OR ALTER TRIGGER dbo.trg_CalculateCancellationCharge
ON dbo.CANCELLATION
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    -- Calculate cancellation charge
    UPDATE C
    SET CancellationCharge =
        CASE
            -- Cancellation is within 48 hours before check-in
            WHEN DATEDIFF(
                MINUTE,
                I.CancellationDate,
                RoomInfo.FirstCheckIn
            ) BETWEEN 0 AND 2879
            THEN ISNULL(RoomInfo.FirstNightTotal, 0)

            -- No charge if cancellation is at least 48 hours earlier
            ELSE 0
        END
    FROM dbo.CANCELLATION AS C
    INNER JOIN inserted AS I
        ON C.CancellationID = I.CancellationID
    OUTER APPLY
    (
        SELECT
            -- Scheduled check-in = stay date + the hotel's standard check-in time (HOTEL.CheckInTime, R17)
            MIN(DATEADD(SECOND,
                        DATEDIFF(SECOND, CAST('00:00:00' AS TIME), H.CheckInTime),
                        CAST(RR.CheckInDate AS DATETIME2)))
                AS FirstCheckIn,

            SUM(
                RR.RoomCharge /
                NULLIF(
                    DATEDIFF(
                        DAY,
                        RR.CheckInDate,
                        RR.CheckOutDate
                    ),
                    0
                )
            ) AS FirstNightTotal

        FROM dbo.RESERVATION_ROOM AS RR
        INNER JOIN dbo.RESERVATION AS RS
            ON RR.ReservationID = RS.ReservationID
        INNER JOIN dbo.HOTEL AS H
            ON RS.HotelID = H.HotelID
        WHERE RR.ReservationID = I.ReservationID
    ) AS RoomInfo;

    -- Update reservation status
    UPDATE R
    SET ReservationStatus = 'Cancelled'
    FROM dbo.RESERVATION AS R
    INNER JOIN inserted AS I
        ON R.ReservationID = I.ReservationID;

END;
GO
