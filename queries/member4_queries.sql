
USE GSHG;
GO

/* =========================================================
   MEMBER 4: CHANGES, CANCELLATIONS AND NO-SHOWS
   Contains 7 SQL Queries (M4-Q1 to M4-Q7)
   ========================================================= */


/* =========================================================
   M4-Q1 (i)
   List reservations cancelled less than 48 hours before
   scheduled check-in, showing the applicable cancellation
   charge.
   ========================================================= */

SELECT
    C.CancellationID,
    R.ReservationID,
    CONCAT(G.FirstName, ' ', G.LastName) AS GuestName,
    H.HotelName,
    C.CancellationDate,
    CheckInInfo.FirstCheckInDateTime AS ScheduledCheckInDateTime,

    DATEDIFF(
        MINUTE,
        C.CancellationDate,
        CheckInInfo.FirstCheckInDateTime
    ) / 60.0 AS HoursBeforeCheckIn,

    C.CancellationCharge

FROM CANCELLATION AS C
INNER JOIN RESERVATION AS R
    ON C.ReservationID = R.ReservationID
INNER JOIN GUEST AS G
    ON R.GuestID = G.GuestID
INNER JOIN HOTEL AS H
    ON R.HotelID = H.HotelID

CROSS APPLY
(
    SELECT
        -- scheduled check-in = earliest stay date + hotel standard check-in time (HOTEL.CheckInTime)
        -- only MIN() is aggregated; the outer H.CheckInTime is added outside the aggregate (avoids Msg 8124)
        DATEADD(SECOND,
                DATEDIFF(SECOND, CAST('00:00:00' AS TIME), H.CheckInTime),
                CAST(MIN(RR.CheckInDate) AS DATETIME2)) AS FirstCheckInDateTime
    FROM RESERVATION_ROOM AS RR
    WHERE RR.ReservationID = R.ReservationID
) AS CheckInInfo

WHERE DATEDIFF(
          MINUTE,
          C.CancellationDate,
          CheckInInfo.FirstCheckInDateTime
      ) BETWEEN 0 AND 2879

ORDER BY
    HoursBeforeCheckIn ASC;
GO


/* =========================================================
   M4-Q2 (ii)
   Show original and revised stay dates for reservations
   changed during a specified month.
   ========================================================= */

DECLARE @ChangeYear INT = 2026;
DECLARE @ChangeMonth INT = 11;

SELECT
    RC.ChangeID,
    R.ReservationID,
    CONCAT(G.FirstName, ' ', G.LastName) AS GuestName,
    H.HotelName,
    RC.ChangeDate,

    RC.OriginalCheckInDate,
    RC.OriginalCheckOutDate,

    RC.NewCheckInDate,
    RC.NewCheckOutDate,

    RC.PriceDifference

FROM RESERVATION_CHANGE AS RC
INNER JOIN RESERVATION_ROOM AS RR
    ON RC.ReservationRoomID = RR.ReservationRoomID
INNER JOIN RESERVATION AS R
    ON RR.ReservationID = R.ReservationID
INNER JOIN GUEST AS G
    ON R.GuestID = G.GuestID
INNER JOIN HOTEL AS H
    ON R.HotelID = H.HotelID

WHERE RC.ChangeDate >=
      DATEFROMPARTS(@ChangeYear, @ChangeMonth, 1)

  AND RC.ChangeDate <
      DATEADD(
          MONTH,
          1,
          DATEFROMPARTS(@ChangeYear, @ChangeMonth, 1)
      )

ORDER BY
    RC.ChangeDate ASC;
GO


/* =========================================================
   M4-Q3 (iii)
   Find guests who have cancelled more than one reservation.
   ========================================================= */

SELECT
    G.GuestID,
    G.FirstName,
    G.LastName,
    G.Email,
    COUNT(C.CancellationID) AS TotalCancelledReservations

FROM GUEST AS G
INNER JOIN RESERVATION AS R
    ON G.GuestID = R.GuestID
INNER JOIN CANCELLATION AS C
    ON R.ReservationID = C.ReservationID

GROUP BY
    G.GuestID,
    G.FirstName,
    G.LastName,
    G.Email

HAVING COUNT(C.CancellationID) > 1

ORDER BY
    TotalCancelledReservations DESC;
GO


/* =========================================================
   M4-Q4 (iv)
   Show the number of no-shows recorded at each hotel
   during a specified date range.
   Sort from highest to lowest.
   Optimised: NO_SHOW.HotelID removes the join to RESERVATION.
   ========================================================= */

DECLARE @NoShowStartDate DATE = '2026-10-01';
DECLARE @NoShowEndDate DATE = '2026-12-31';

SELECT
    H.HotelID,
    H.HotelName,
    COUNT(NS.NoShowID) AS TotalNoShows

FROM HOTEL AS H
INNER JOIN NO_SHOW AS NS
    ON H.HotelID = NS.HotelID      -- HotelID is duplicated in NO_SHOW (denormalisation), so RESERVATION is not joined

WHERE NS.NoShowDate >= @NoShowStartDate
  AND NS.NoShowDate < DATEADD(DAY, 1, @NoShowEndDate)

GROUP BY
    H.HotelID,
    H.HotelName

ORDER BY
    TotalNoShows DESC,
    H.HotelName ASC;
GO


/* =========================================================
   M4-Q5 (v)
   Show cancellation counts by hotel and month for a
   specified year, including hotel subtotals and grand total.
   Uses ROLLUP.
   Optimised: CANCELLATION.HotelID removes the join to RESERVATION.
   ========================================================= */

DECLARE @CancellationYear INT = 2026;

;WITH CancellationData AS
(
    SELECT
        H.HotelID,
        H.HotelName,
        MONTH(C.CancellationDate) AS CancellationMonth

    FROM CANCELLATION AS C
    INNER JOIN HOTEL AS H
        ON C.HotelID = H.HotelID

    WHERE C.CancellationDate >=
          DATEFROMPARTS(@CancellationYear, 1, 1)

      AND C.CancellationDate <
          DATEFROMPARTS(@CancellationYear + 1, 1, 1)
)

SELECT
    CASE
        WHEN GROUPING(HotelID) = 1
            THEN 'GRAND TOTAL'
        ELSE HotelName
    END AS HotelName,

    CASE
        WHEN GROUPING(CancellationMonth) = 0
            THEN DATENAME(MONTH, DATEFROMPARTS(@CancellationYear, CancellationMonth, 1))
        WHEN GROUPING(HotelID) = 1
            THEN 'All Months'
        ELSE 'Hotel Subtotal'
    END AS CancellationMonth,

    COUNT(*) AS TotalCancellations

FROM CancellationData

GROUP BY ROLLUP
(
    HotelID,
    HotelName,
    CancellationMonth
)

-- Keep monthly details, hotel subtotals and grand total.
-- Exclude the unnecessary intermediate HotelID subtotal.
HAVING GROUPING_ID(
    HotelID,
    HotelName,
    CancellationMonth
) IN (0, 1, 7)

ORDER BY
    GROUPING(HotelID),
    HotelID,
    GROUPING(CancellationMonth),
    CancellationData.CancellationMonth;
GO


/* =========================================================
   M4-Q6 (vi)
   Identify the hotel with the highest cancellation rate
   for a specified year.

   Cancellation Rate =
   (Reservations created in the year that were cancelled
   / Total reservations created in the year) * 100

   This uses a reservation creation-year cohort.
   ========================================================= */

DECLARE @RateYear INT = 2026;

;WITH HotelCancellationRates AS
(
    SELECT
        H.HotelID,
        H.HotelName,

        COUNT(DISTINCT R.ReservationID)
            AS TotalReservations,

        COUNT(
            DISTINCT CASE
                WHEN C.CancellationID IS NOT NULL
                THEN R.ReservationID
            END
        ) AS TotalCancelledReservations,

        CAST(
            COUNT(
                DISTINCT CASE
                    WHEN C.CancellationID IS NOT NULL
                    THEN R.ReservationID
                END
            ) * 100.0
            /
            NULLIF(COUNT(DISTINCT R.ReservationID), 0)
            AS DECIMAL(5,2)
        ) AS CancellationRatePercentage

    FROM HOTEL AS H
    INNER JOIN RESERVATION AS R
        ON H.HotelID = R.HotelID
    LEFT JOIN CANCELLATION AS C
        ON R.ReservationID = C.ReservationID

    WHERE R.ReservationDate >=
          DATEFROMPARTS(@RateYear, 1, 1)

      AND R.ReservationDate <
          DATEFROMPARTS(@RateYear + 1, 1, 1)

    GROUP BY
        H.HotelID,
        H.HotelName
)

SELECT TOP (1) WITH TIES
    HotelID,
    HotelName,
    TotalReservations,
    TotalCancelledReservations,
    CancellationRatePercentage

FROM HotelCancellationRates

ORDER BY
    CancellationRatePercentage DESC;
GO


/* =========================================================
   M4-Q7 (vii) - ADDITIONAL QUERY
   Calculate the no-show rate for each hotel during a
   specified date range.

   No-show Rate =
   (Reserved rooms whose reservation was a no-show /
    Eligible reserved rooms) * 100

   Eligible reserved rooms:
   RESERVATION_ROOM rows with a scheduled check-in date within
   the selected period, on reservations that were not cancelled
   by the guest. A no-show reservation has status 'Cancelled'
   (design decision) but is still eligible, so it is kept via
   its NO_SHOW row.
   ========================================================= */

DECLARE @NoShowRateStartDate DATE = '2026-10-01';
DECLARE @NoShowRateEndDate DATE = '2026-12-31';

SELECT
    H.HotelID,
    H.HotelName,

    COUNT(DISTINCT RR.ReservationRoomID)
        AS TotalEligibleRoomAssignments,

    COUNT(
        DISTINCT CASE
            WHEN NS.NoShowID IS NOT NULL
            THEN RR.ReservationRoomID
        END
    ) AS TotalNoShows,

    CAST(
        COUNT(
            DISTINCT CASE
                WHEN NS.NoShowID IS NOT NULL
                THEN RR.ReservationRoomID
            END
        ) * 100.0
        /
        NULLIF(
            COUNT(DISTINCT RR.ReservationRoomID),
            0
        )
        AS DECIMAL(5,2)
    ) AS NoShowRatePercentage

FROM HOTEL AS H

LEFT JOIN RESERVATION AS R
    ON H.HotelID = R.HotelID

LEFT JOIN NO_SHOW AS NS
    ON R.ReservationID = NS.ReservationID

LEFT JOIN RESERVATION_ROOM AS RR
    ON R.ReservationID = RR.ReservationID
   AND RR.CheckInDate >= @NoShowRateStartDate
   AND RR.CheckInDate < DATEADD(DAY, 1, @NoShowRateEndDate)
   AND (R.ReservationStatus <> 'Cancelled' OR NS.NoShowID IS NOT NULL)

GROUP BY
    H.HotelID,
    H.HotelName

ORDER BY
    NoShowRatePercentage DESC;
GO
