/*
 Member      : Member 2
 Item        : Trigger
 Purpose     : Enforce maximum room occupancy limit and adult occupant requirement
 Business rule supported : R4 (Each room has a maximum occupancy), R8 (Every person staying must be recorded), R9 (At least one adult 18+ per occupied room)
 Approach    : AFTER triggers on ROOM_OCCUPANT (capacity + standing adult invariant) and RESERVATION_ROOM (adult presence at check-in)
 Justification : Multi-table aggregate constraints cannot be enforced via standard CHECK constraints. Triggers prevent bypassing capacity and age policies via direct table inserts or bulk updates.
 Depends on  : ROOM_OCCUPANT, RESERVATION_ROOM, ROOM_CATEGORY, GUEST
*/

USE GSHG;
GO

-- 1. Trigger: trg_EnforceMaxRoomOccupancy
-- Validates that room occupants do not exceed the category's MaxOccupancy limit
CREATE OR ALTER TRIGGER trg_EnforceMaxRoomOccupancy
ON ROOM_OCCUPANT
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT ro.ReservationRoomID
        FROM ROOM_OCCUPANT ro
        JOIN RESERVATION_ROOM rr ON ro.ReservationRoomID = rr.ReservationRoomID
        JOIN ROOM_CATEGORY rc ON rr.RoomCategoryID = rc.RoomCategoryID
        WHERE ro.ReservationRoomID IN (SELECT DISTINCT ReservationRoomID FROM inserted)
        GROUP BY ro.ReservationRoomID, rc.MaxOccupancy
        HAVING COUNT(ro.GuestID) > rc.MaxOccupancy
    )
    BEGIN
        RAISERROR ('Transaction aborted: Assigned occupants exceed the maximum occupancy limit for the room category (Rule R4).', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

-- 2. Trigger: trg_ValidateAdultOccupantOnCheckIn
-- Enforces Case Study Rule R9 at the moment a room is checked in: at least one adult (18+)
-- must be registered when ActualCheckIn is first set (NULL -> timestamp).
CREATE OR ALTER TRIGGER trg_ValidateAdultOccupantOnCheckIn
ON RESERVATION_ROOM
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Trigger fires when ActualCheckIn is updated from NULL to a timestamp
    IF UPDATE(ActualCheckIn)
    BEGIN
        IF EXISTS (
            SELECT i.ReservationRoomID
            FROM inserted i
            JOIN deleted d ON i.ReservationRoomID = d.ReservationRoomID
            WHERE i.ActualCheckIn IS NOT NULL
              AND d.ActualCheckIn IS NULL
              AND NOT EXISTS (
                  SELECT 1
                  FROM ROOM_OCCUPANT ro
                  JOIN GUEST g ON ro.GuestID = g.GuestID
                  WHERE ro.ReservationRoomID = i.ReservationRoomID
                    AND (
                        ro.GuestType = 'Adult'
                        OR (
                            g.DateOfBirth IS NOT NULL
                            AND (DATEDIFF(YEAR, g.DateOfBirth, i.CheckInDate) - 
                                 CASE 
                                     WHEN DATEADD(YEAR, DATEDIFF(YEAR, g.DateOfBirth, i.CheckInDate), g.DateOfBirth) > i.CheckInDate 
                                     THEN 1 ELSE 0 
                                 END) >= 18
                        )
                    )
              )
        )
        BEGIN
            RAISERROR ('Check-in failed: Case Study Rule R9 requires at least one registered adult (18+) occupant per room.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END
    END
END;
GO

-- 3. Trigger: trg_EnforceAdultOccupantOnOccupantChange
-- Keeps Rule R9 true as a standing invariant for rooms that are already checked in.
-- The check-in trigger above only validates at the NULL -> timestamp transition; it cannot
-- see a later DELETE or UPDATE of ROOM_OCCUPANT that removes the room's only adult. This
-- trigger closes that gap: for any ROOM_OCCUPANT insert/update/delete, if the affected room
-- has an ActualCheckIn set and is not yet checked out, it must still have at least one adult.
CREATE OR ALTER TRIGGER trg_EnforceAdultOccupantOnOccupantChange
ON ROOM_OCCUPANT
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Collect every ReservationRoomID touched by this statement (inserted or deleted sides)
    IF EXISTS (
        SELECT rr.ReservationRoomID
        FROM RESERVATION_ROOM rr
        WHERE rr.ReservationRoomID IN (
                SELECT ReservationRoomID FROM inserted
                UNION
                SELECT ReservationRoomID FROM deleted
              )
          AND rr.ActualCheckIn IS NOT NULL          -- room is checked in
          AND rr.ActualCheckOut IS NULL             -- and not yet checked out
          AND NOT EXISTS (
              SELECT 1
              FROM ROOM_OCCUPANT ro
              JOIN GUEST g ON ro.GuestID = g.GuestID
              WHERE ro.ReservationRoomID = rr.ReservationRoomID
                AND (
                    ro.GuestType = 'Adult'
                    OR (
                        g.DateOfBirth IS NOT NULL
                        AND (DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate) -
                             CASE 
                                 WHEN DATEADD(YEAR, DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate), g.DateOfBirth) > rr.CheckInDate 
                                 THEN 1 ELSE 0 
                             END) >= 18
                    )
                )
          )
    )
    BEGIN
        RAISERROR ('Occupant change rejected: Case Study Rule R9 requires at least one registered adult (18+) in a checked-in room.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO
