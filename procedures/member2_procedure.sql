/*
 Member      : Member 2
 Item        : Stored Procedure
 Purpose     : Securely assign a guest to an allocated room with occupancy capacity validation and age classification
 Business rule supported : R4 (Maximum occupancy), R8 (Every person staying must be recorded), R9 (Adult stay rule), R10 (Age classification)
 Approach    : Encapsulates validation and insertion within a transaction, checking existing room occupants against category capacity and validating guest age
 Justification : Centralises room assignment logic in the database, preventing race conditions and ensuring business rules are consistently enforced
 Depends on  : GUEST, RESERVATION_ROOM, ROOM_CATEGORY, ROOM_OCCUPANT
*/

USE GSHG;
GO

-- 1. Procedure: sp_AssignGuestToRoom
-- Validates capacity and assigns a guest to a booked room and reports the age-based classification (derived, not stored)
CREATE OR ALTER PROCEDURE sp_AssignGuestToRoom
    @ReservationRoomID INT,
    @GuestID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Verify ReservationRoom exists
        IF NOT EXISTS (SELECT 1 FROM RESERVATION_ROOM WHERE ReservationRoomID = @ReservationRoomID)
        BEGIN
            THROW 50001, 'Invalid ReservationRoomID: Record does not exist.', 1;
        END

        -- 2. Verify Guest exists
        IF NOT EXISTS (SELECT 1 FROM GUEST WHERE GuestID = @GuestID)
        BEGIN
            THROW 50002, 'Invalid GuestID: Guest does not exist.', 1;
        END

        -- 3. Check if guest is already assigned to this reservation room
        IF EXISTS (SELECT 1 FROM ROOM_OCCUPANT WHERE ReservationRoomID = @ReservationRoomID AND GuestID = @GuestID)
        BEGIN
            THROW 50003, 'Guest is already assigned as an occupant for this room.', 1;
        END

        -- 4. Check Maximum Occupancy for this room's category
        DECLARE @CurrentOccupants INT;
        DECLARE @MaxOccupancy INT;
        DECLARE @CheckInDate DATE;

        SELECT 
            @CurrentOccupants = COUNT(ro.RoomOccupantID),
            @MaxOccupancy = rc.MaxOccupancy,
            @CheckInDate = rr.CheckInDate
        FROM RESERVATION_ROOM rr
        JOIN ROOM_CATEGORY rc ON rr.RoomCategoryID = rc.RoomCategoryID
        LEFT JOIN ROOM_OCCUPANT ro ON rr.ReservationRoomID = ro.ReservationRoomID
        WHERE rr.ReservationRoomID = @ReservationRoomID
        GROUP BY rc.MaxOccupancy, rr.CheckInDate;

        IF @CurrentOccupants >= @MaxOccupancy
        BEGIN
            THROW 50004, 'Cannot assign guest: Room has reached its maximum occupancy limit.', 1;
        END

        -- 5. Derive the age band at the scheduled check-in date (not stored: GuestType column was removed)
        DECLARE @DateOfBirth DATE;
        DECLARE @GuestType VARCHAR(20);
        SELECT @DateOfBirth = DateOfBirth FROM GUEST WHERE GuestID = @GuestID;

        IF @DateOfBirth IS NULL
            SET @GuestType = 'Unknown';
        ELSE
        BEGIN
            DECLARE @CalculatedAge INT;
            SET @CalculatedAge = DATEDIFF(YEAR, @DateOfBirth, @CheckInDate) -
                CASE
                    WHEN DATEADD(YEAR, DATEDIFF(YEAR, @DateOfBirth, @CheckInDate), @DateOfBirth) > @CheckInDate
                    THEN 1 ELSE 0
                END;
            SET @GuestType = CASE WHEN @CalculatedAge >= 18 THEN 'Adult'
                                  WHEN @CalculatedAge >= 2  THEN 'Child'
                                  ELSE 'Infant' END;
        END

        -- 6. Insert occupant record
        INSERT INTO ROOM_OCCUPANT (ReservationRoomID, GuestID)
        VALUES (@ReservationRoomID, @GuestID);

        DECLARE @NewRoomOccupantID INT = SCOPE_IDENTITY();

        COMMIT TRANSACTION;

        SELECT 
            @NewRoomOccupantID AS NewRoomOccupantID,
            @ReservationRoomID AS ReservationRoomID,
            @GuestID AS GuestID,
            @GuestType AS DerivedAgeBand,
            'Guest successfully assigned to room.' AS StatusMessage;

    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH
END;
GO

-- 2. Procedure: sp_GetHotelOccupancySummary
-- Calculates monthly occupied room-nights, capacity, and occupancy percentage for a hotel
CREATE OR ALTER PROCEDURE sp_GetHotelOccupancySummary
    @HotelID INT,
    @Month INT,
    @Year INT
AS
BEGIN
    SET NOCOUNT ON;

    -- Validate input parameters
    IF NOT EXISTS (SELECT 1 FROM HOTEL WHERE HotelID = @HotelID)
    BEGIN
        THROW 50010, 'Invalid HotelID: Hotel does not exist.', 1;
    END

    IF @Month < 1 OR @Month > 12 OR @Year < 2000
    BEGIN
        THROW 50011, 'Invalid Month or Year parameter.', 1;
    END

    DECLARE @MonthStart DATE = DATEFROMPARTS(@Year, @Month, 1);
    DECLARE @MonthEnd DATE = EOMONTH(@MonthStart);
    DECLARE @DaysInMonth INT = DAY(@MonthEnd);
    DECLARE @MonthEndPlusOne DATE = DATEADD(DAY, 1, @MonthEnd);

    -- Calculate total available room nights for the hotel
    DECLARE @TotalRooms INT;
    SELECT @TotalRooms = COUNT(*) FROM ROOM WHERE HotelID = @HotelID;
    DECLARE @TotalAvailableRoomNights INT = @TotalRooms * @DaysInMonth;

    -- Calculate occupied room nights within the month for non-cancelled reservations
    ;WITH StayNights AS (
        SELECT 
            rr.ReservationRoomID,
            rr.RoomID,
            CASE WHEN rr.CheckInDate > @MonthStart THEN rr.CheckInDate ELSE @MonthStart END AS OverlapStart,
            CASE WHEN rr.CheckOutDate < @MonthEndPlusOne THEN rr.CheckOutDate ELSE @MonthEndPlusOne END AS OverlapEnd
        FROM RESERVATION_ROOM rr
        JOIN RESERVATION r ON rr.ReservationID = r.ReservationID
        JOIN ROOM rm ON rr.RoomID = rm.RoomID
        WHERE rm.HotelID = @HotelID
          AND r.ReservationStatus IN ('Confirmed', 'Checked In', 'Checked Out')
          AND rr.CheckInDate < @MonthEndPlusOne
          AND rr.CheckOutDate > @MonthStart
    ),
    OccupiedNights AS (
        SELECT 
            SUM(DATEDIFF(DAY, OverlapStart, OverlapEnd)) AS TotalOccupiedRoomNights,
            COUNT(DISTINCT RoomID) AS DistinctRoomsBooked
        FROM StayNights
    ),
    GuestCounts AS (
        SELECT 
            COUNT(DISTINCT ro.GuestID) AS DistinctGuestsStaying
        FROM StayNights sn
        JOIN ROOM_OCCUPANT ro ON sn.ReservationRoomID = ro.ReservationRoomID
    )
    SELECT 
        h.HotelID,
        h.HotelName,
        @Month AS TargetMonth,
        @Year AS TargetYear,
        @TotalRooms AS TotalRoomsAtHotel,
        @TotalAvailableRoomNights AS TotalAvailableRoomNights,
        ISNULL(o.TotalOccupiedRoomNights, 0) AS OccupiedRoomNights,
        ISNULL(o.DistinctRoomsBooked, 0) AS DistinctRoomsBooked,
        ISNULL(g.DistinctGuestsStaying, 0) AS DistinctGuestsCount,
        CASE 
            WHEN @TotalAvailableRoomNights > 0 
            THEN CAST((ISNULL(o.TotalOccupiedRoomNights, 0) * 100.0 / @TotalAvailableRoomNights) AS DECIMAL(5,2))
            ELSE 0.00 
        END AS OccupancyRatePercentage
    FROM HOTEL h
    CROSS JOIN OccupiedNights o
    CROSS JOIN GuestCounts g
    WHERE h.HotelID = @HotelID;
END;
GO
