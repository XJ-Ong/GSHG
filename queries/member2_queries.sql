/*
 Member      : Member 2
 Item        : 7 SQL Queries (M2-Q1 to M2-Q7)
 Purpose     : Advanced analytical queries for guests and room occupancy
 Business rule supported : R4 (Maximum occupancy), R8 (Person staying must be recorded), R9 (Adult rule), R10 (Age bands), R15 (Overlaps), R19 (Actual check-in/out)
 Approach    : ANSI SQL / T-SQL queries leveraging CTEs, window functions, conditional aggregation, and GROUP BY ROLLUP
 Justification : Fully satisfies assessment requirements for Member 2 with accurate age derivation and occupancy metrics
 Depends on  : GSHG Database Schema and Seed Data
*/

USE GSHG;
GO


-- Query M2-Q1 (i)
-- Each guest's ID, name, total completed stays; most frequent first
-- Business concept: A completed stay corresponds to ReservationStatus = 'Checked Out'.
PRINT '--- Running M2-Q1 (i): Guest Stay Frequency ---';
GO

SELECT 
    g.GuestID,
    g.FirstName,
    g.LastName,
    g.Email,
    COUNT(DISTINCT r.ReservationID) AS TotalCompletedStays
FROM GUEST g
LEFT JOIN ROOM_OCCUPANT ro ON g.GuestID = ro.GuestID
LEFT JOIN RESERVATION_ROOM rr ON ro.ReservationRoomID = rr.ReservationRoomID
LEFT JOIN RESERVATION r ON rr.ReservationID = r.ReservationID 
                       AND r.ReservationStatus = 'Checked Out'
GROUP BY 
    g.GuestID, 
    g.FirstName, 
    g.LastName, 
    g.Email
ORDER BY 
    TotalCompletedStays DESC, 
    g.LastName ASC, 
    g.FirstName ASC;
GO


-- Query M2-Q2 (ii)
-- Names and ages of all guests assigned to a given reservation and room
-- Business concept: Age is dynamically derived at the stay's CheckInDate (3NF).
-- Default parameter: ReservationID = 1, RoomNumber = '201'
PRINT '--- Running M2-Q2 (ii): Names and Ages of Guests in a Specific Stay ---';
GO

DECLARE @TargetReservationID INT = 1;
DECLARE @TargetRoomNumber VARCHAR(20) = '201';

SELECT 
    r.ReservationID,
    rm.RoomNumber,
    rc.CategoryName,
    rr.CheckInDate,
    rr.CheckOutDate,
    g.GuestID,
    CONCAT(g.FirstName, ' ', g.LastName) AS GuestFullName,
    g.DateOfBirth,
    a.Age AS AgeAtCheckIn,
    CASE WHEN a.Age >= 18 THEN 'Adult' WHEN a.Age >= 2 THEN 'Child' ELSE 'Infant' END AS AgeBand  -- derived (GuestType column removed)
FROM RESERVATION r
JOIN RESERVATION_ROOM rr ON r.ReservationID = rr.ReservationID
JOIN ROOM rm ON rr.RoomID = rm.RoomID
JOIN ROOM_CATEGORY rc ON rr.RoomCategoryID = rc.RoomCategoryID
JOIN ROOM_OCCUPANT ro ON rr.ReservationRoomID = ro.ReservationRoomID
JOIN GUEST g ON ro.GuestID = g.GuestID
CROSS APPLY (
    SELECT DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate) -
           CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate), g.DateOfBirth) > rr.CheckInDate
                THEN 1 ELSE 0 END AS Age
) a
WHERE r.ReservationID = @TargetReservationID
  AND rm.RoomNumber = @TargetRoomNumber
ORDER BY 
    AgeAtCheckIn DESC, 
    g.LastName ASC;
GO


-- Query M2-Q3 (iii)
-- Room assignments where occupants reach the room's maximum occupancy
-- Business concept: Highlights full room capacity utilisation.
PRINT '--- Running M2-Q3 (iii): Room Assignments at Maximum Capacity ---';
GO

SELECT 
    rr.ReservationRoomID,
    r.ReservationID,
    h.HotelName,
    rm.RoomNumber,
    rc.CategoryName,
    rc.MaxOccupancy,
    COUNT(ro.GuestID) AS CurrentOccupantCount,
    STRING_AGG(CONCAT(g.FirstName, ' ', g.LastName), ', ') AS OccupantNames
FROM RESERVATION_ROOM rr
JOIN RESERVATION r ON rr.ReservationID = r.ReservationID
JOIN ROOM_CATEGORY rc ON rr.RoomCategoryID = rc.RoomCategoryID
LEFT JOIN ROOM rm ON rr.RoomID = rm.RoomID
LEFT JOIN HOTEL h ON rm.HotelID = h.HotelID
JOIN ROOM_OCCUPANT ro ON rr.ReservationRoomID = ro.ReservationRoomID
JOIN GUEST g ON ro.GuestID = g.GuestID
GROUP BY 
    rr.ReservationRoomID,
    r.ReservationID,
    h.HotelName,
    rm.RoomNumber,
    rc.CategoryName,
    rc.MaxOccupancy
HAVING 
    COUNT(ro.GuestID) >= rc.MaxOccupancy
ORDER BY 
    rc.MaxOccupancy DESC, 
    rr.ReservationRoomID ASC;
GO


-- Query M2-Q4 (iv)
-- Reservations with at least one child and at least one adult
-- Business concept / age bands (reconciling the two case-study rules):
--   R9  : "Adult" = Age >= 18 (the adult-presence threshold).
--   R10 : "Infant" = Age < 2 (free if no extra bed); the reduced child rate applies under 12.
--   "Child" here means any non-adult, non-infant occupant (Age 2..17), i.e. a minor who is
--   not an infant. ReducedRateChild (Age < 12) is surfaced separately so the R10 rate band
--   is visible without collapsing it into the occupant classification.
PRINT '--- Running M2-Q4 (iv): Family Stays (At least One Adult and One Child) ---';
GO

;WITH OccupantAges AS (
    SELECT 
        rr.ReservationID,
        ro.GuestID,
        CONCAT(g.FirstName, ' ', g.LastName) AS GuestName,
        DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate) - 
            CASE 
                WHEN DATEADD(YEAR, DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate), g.DateOfBirth) > rr.CheckInDate 
                THEN 1 ELSE 0 
            END AS Age
    FROM RESERVATION_ROOM rr
    JOIN ROOM_OCCUPANT ro ON rr.ReservationRoomID = ro.ReservationRoomID
    JOIN GUEST g ON ro.GuestID = g.GuestID
)
SELECT 
    r.ReservationID,
    r.ReservationDate,
    r.ReservationStatus,
    COUNT(CASE WHEN oa.Age >= 18 THEN 1 END) AS AdultCount,
    COUNT(CASE WHEN oa.Age >= 2 AND oa.Age < 18 THEN 1 END) AS ChildCount,
    COUNT(CASE WHEN oa.Age >= 2 AND oa.Age < 12 THEN 1 END) AS ReducedRateChildCount, -- R10: reduced child rate under 12
    COUNT(CASE WHEN oa.Age < 2 THEN 1 END) AS InfantCount,
    COUNT(*) AS TotalOccupants,
    STRING_AGG(oa.GuestName, '; ') AS AllOccupantNames
FROM RESERVATION r
JOIN OccupantAges oa ON r.ReservationID = oa.ReservationID
GROUP BY 
    r.ReservationID, 
    r.ReservationDate, 
    r.ReservationStatus
HAVING 
    COUNT(CASE WHEN oa.Age >= 18 THEN 1 END) >= 1
    AND COUNT(CASE WHEN oa.Age >= 2 AND oa.Age < 18 THEN 1 END) >= 1
ORDER BY 
    r.ReservationID ASC;
GO


-- Query M2-Q5 (v)
-- Adults/children/infants per hotel on a date, with hotel subtotals and grand total (ROLLUP)
-- Business concept: Daily guest demographic census across properties.
-- Age bands: Adult >= 18 (R9); Child 2..17; Infant < 2 (R10). ReducedRateChild (< 12)
--   shown separately so the R10 rate band is visible.
-- Active-on-date status: a guest is counted as present if the stay spans the target date and
--   the reservation is Confirmed, Checked In, or Checked Out. "Checked Out" is included on
--   purpose so a date inside a since-completed stay is still counted (a past census).
-- Default parameter: TargetDate = '2026-10-06'
PRINT '--- Running M2-Q5 (v): Guest Age-Band Census per Hotel with ROLLUP ---';
GO

DECLARE @TargetDate DATE = '2026-12-21';

;WITH GuestsOnDate AS (
    SELECT 
        h.HotelID,
        h.HotelName,
        ro.GuestID,
        DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate) - 
            CASE 
                WHEN DATEADD(YEAR, DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate), g.DateOfBirth) > rr.CheckInDate 
                THEN 1 ELSE 0 
            END AS Age
    FROM RESERVATION_ROOM rr
    JOIN RESERVATION r ON rr.ReservationID = r.ReservationID
    JOIN ROOM rm ON rr.RoomID = rm.RoomID
    JOIN HOTEL h ON rm.HotelID = h.HotelID
    JOIN ROOM_OCCUPANT ro ON rr.ReservationRoomID = ro.ReservationRoomID
    JOIN GUEST g ON ro.GuestID = g.GuestID
    WHERE rr.CheckInDate <= @TargetDate 
      AND rr.CheckOutDate > @TargetDate
      AND r.ReservationStatus IN ('Confirmed', 'Checked In', 'Checked Out')
)
SELECT 
    CASE 
        WHEN GROUPING(HotelName) = 1 THEN '== ALL HOTELS (GRAND TOTAL) ==' 
        ELSE HotelName 
    END AS HotelName,
    COUNT(CASE WHEN Age >= 18 THEN 1 END) AS AdultCount,
    COUNT(CASE WHEN Age >= 2 AND Age < 18 THEN 1 END) AS ChildCount,
    COUNT(CASE WHEN Age >= 2 AND Age < 12 THEN 1 END) AS ReducedRateChildCount, -- R10: reduced child rate under 12
    COUNT(CASE WHEN Age < 2 THEN 1 END) AS InfantCount,
    COUNT(*) AS TotalOccupantsOnDate
FROM GuestsOnDate
GROUP BY ROLLUP (HotelName);
GO


-- Query M2-Q6 (vi)
-- Accessible rooms assigned to guests in a date range
-- Business concept: Auditing allocation of wheelchair/accessible rooms (R5).
-- Date window is inclusive of both @StartDate and @EndDate. @EndDateExclusive is the day
--   after @EndDate so a stay that checks in exactly on @EndDate is still included
--   (half-open overlap test, matching M2-Q7).
-- Default parameters: StartDate = '2026-10-01', EndDate = '2026-12-31'
PRINT '--- Running M2-Q6 (vi): Accessible Room Allocations ---';
GO

DECLARE @StartDate DATE = '2026-10-01';
DECLARE @EndDate DATE = '2026-12-31';
DECLARE @EndDateExclusive DATE = DATEADD(DAY, 1, @EndDate);

SELECT 
    h.HotelName,
    rm.RoomNumber,
    rm.FloorNumber,
    rc.CategoryName,
    rm.IsAccessible,
    r.ReservationID,
    r.ReservationStatus,
    rr.CheckInDate,
    rr.CheckOutDate,
    g.GuestID,
    CONCAT(g.FirstName, ' ', g.LastName) AS GuestName,
    g.Phone,
    g.Email,
    a.Age AS AgeAtCheckIn,
    CASE WHEN a.Age >= 18 THEN 'Adult' WHEN a.Age >= 2 THEN 'Child' ELSE 'Infant' END AS AgeBand  -- derived (GuestType column removed)
FROM RESERVATION_ROOM rr
JOIN RESERVATION r ON rr.ReservationID = r.ReservationID
JOIN ROOM rm ON rr.RoomID = rm.RoomID
JOIN HOTEL h ON rm.HotelID = h.HotelID
JOIN ROOM_CATEGORY rc ON rm.RoomCategoryID = rc.RoomCategoryID
JOIN ROOM_OCCUPANT ro ON rr.ReservationRoomID = ro.ReservationRoomID
JOIN GUEST g ON ro.GuestID = g.GuestID
CROSS APPLY (
    SELECT DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate) -
           CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate), g.DateOfBirth) > rr.CheckInDate
                THEN 1 ELSE 0 END AS Age
) a
WHERE rm.IsAccessible = 1
  AND r.ReservationStatus <> 'Cancelled'      -- cancelled and no-show reservations hold no room
  AND rr.CheckInDate < @EndDateExclusive
  AND rr.CheckOutDate > @StartDate
ORDER BY 
    h.HotelName ASC, 
    rm.RoomNumber ASC, 
    rr.CheckInDate ASC, 
    g.LastName ASC;
GO


-- Query M2-Q7 (vii)
-- Extra Query: Monthly room occupancy rate (%) and distinct guest count per hotel & category
-- Business concept: High-value hospitality KPI:
--   Available Room Nights = Total Rooms in Category * Calendar Days in Month
--   Occupied Room Nights  = Sum of overlapping nights for active reservations
--   Occupancy Rate (%)    = (Occupied Room Nights / Available Room Nights) * 100
-- Default parameters: Month = 10, Year = 2026 (October 2026)
PRINT '--- Running M2-Q7 (vii): Monthly Room Occupancy Rate (%) & Distinct Guests ---';
GO

DECLARE @TargetMonth INT = 10;
DECLARE @TargetYear INT = 2026;

DECLARE @MonthStart DATE = DATEFROMPARTS(@TargetYear, @TargetMonth, 1);
DECLARE @MonthEnd DATE = EOMONTH(@MonthStart);
DECLARE @DaysInMonth INT = DAY(@MonthEnd);
DECLARE @MonthEndExclusive DATE = DATEADD(DAY, 1, @MonthEnd);

;WITH CategoryCapacity AS (
    -- Total physical rooms and available room-nights per hotel and category
    SELECT 
        h.HotelID,
        h.HotelName,
        rc.RoomCategoryID,
        rc.CategoryName,
        COUNT(rm.RoomID) AS PhysicalRoomCount,
        COUNT(rm.RoomID) * @DaysInMonth AS TotalAvailableRoomNights
    FROM HOTEL h
    CROSS JOIN ROOM_CATEGORY rc
    LEFT JOIN ROOM rm ON h.HotelID = rm.HotelID AND rc.RoomCategoryID = rm.RoomCategoryID
    GROUP BY h.HotelID, h.HotelName, rc.RoomCategoryID, rc.CategoryName
),
MonthlyOccupiedNights AS (
    -- Occupied room-nights per hotel and category, computed per RESERVATION_ROOM.
    -- Important: do NOT join ROOM_OCCUPANT here. A reservation room has many occupant rows,
    -- and joining them before SUM(DATEDIFF(...)) multiplies the nights by the occupant count
    -- (e.g. a 3-night Deluxe stay with 2 occupants would wrongly total 6 room-nights).
    -- Occupied nights are attributed to the PHYSICAL room's category (rm.RoomCategoryID),
    -- the same source CategoryCapacity counts available nights from, so the two sides bucket
    -- consistently even when a booking's requested category differs from the assigned room's.
    -- Bookings with no assigned room (RoomID NULL) occupy no physical room and are excluded
    -- by the INNER JOIN to ROOM.
    SELECT 
        rm.HotelID,
        rm.RoomCategoryID,
        SUM(
            DATEDIFF(
                DAY,
                CASE WHEN rr.CheckInDate > @MonthStart THEN rr.CheckInDate ELSE @MonthStart END,
                CASE WHEN rr.CheckOutDate < @MonthEndExclusive THEN rr.CheckOutDate ELSE @MonthEndExclusive END
            )
        ) AS OccupiedRoomNights
    FROM RESERVATION_ROOM rr
    JOIN RESERVATION r ON rr.ReservationID = r.ReservationID
    JOIN ROOM rm ON rr.RoomID = rm.RoomID
    WHERE r.ReservationStatus IN ('Confirmed', 'Checked In', 'Checked Out')
      AND rr.CheckInDate < @MonthEndExclusive
      AND rr.CheckOutDate > @MonthStart
    GROUP BY rm.HotelID, rm.RoomCategoryID
),
MonthlyDistinctGuests AS (
    -- Distinct guests per hotel and category, computed separately so the one-to-many fan-out
    -- to ROOM_OCCUPANT cannot affect the room-nights sum above.
    SELECT 
        rm.HotelID,
        rm.RoomCategoryID,
        COUNT(DISTINCT ro.GuestID) AS DistinctGuestCount
    FROM RESERVATION_ROOM rr
    JOIN RESERVATION r ON rr.ReservationID = r.ReservationID
    JOIN ROOM rm ON rr.RoomID = rm.RoomID
    JOIN ROOM_OCCUPANT ro ON rr.ReservationRoomID = ro.ReservationRoomID
    WHERE r.ReservationStatus IN ('Confirmed', 'Checked In', 'Checked Out')
      AND rr.CheckInDate < @MonthEndExclusive
      AND rr.CheckOutDate > @MonthStart
    GROUP BY rm.HotelID, rm.RoomCategoryID
)
SELECT 
    cc.HotelName,
    cc.CategoryName,
    @TargetMonth AS ReportingMonth,
    @TargetYear AS ReportingYear,
    cc.PhysicalRoomCount,
    cc.TotalAvailableRoomNights,
    ISNULL(mon.OccupiedRoomNights, 0) AS OccupiedRoomNights,
    ISNULL(mdg.DistinctGuestCount, 0) AS DistinctGuestCount,
    CASE 
        WHEN cc.TotalAvailableRoomNights > 0 
        THEN CAST((ISNULL(mon.OccupiedRoomNights, 0) * 100.0 / cc.TotalAvailableRoomNights) AS DECIMAL(5,2))
        ELSE 0.00 
    END AS OccupancyRatePercentage
FROM CategoryCapacity cc
LEFT JOIN MonthlyOccupiedNights mon ON cc.HotelID = mon.HotelID 
                                  AND cc.RoomCategoryID = mon.RoomCategoryID
LEFT JOIN MonthlyDistinctGuests mdg ON cc.HotelID = mdg.HotelID
                                  AND cc.RoomCategoryID = mdg.RoomCategoryID
ORDER BY 
    cc.HotelName ASC, 
    cc.CategoryName ASC;
GO
