/*
 Member      : Member 1
 Item        : Constraint
 Purpose     : Stop impossible stay dates and impossible actual check-in / check-out times
 Business rule supported : Stay dates must be valid; availability checks (overlap tests) assume CheckOutDate > CheckInDate
 Approach    : CHECK constraints on RESERVATION_ROOM, added only if they do not already exist
 Justification : The overlap test used by the availability query and trigger
                 (existing.CheckInDate < new.CheckOutDate AND existing.CheckOutDate > new.CheckInDate)
                 only works when every stay has at least one night. A CHECK is enforced by the engine
                 on every insert/update, so no application code can bypass it.
 Depends on  : RESERVATION_ROOM
*/

USE GSHG;
GO

-- 1. A stay must have at least one night
IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE name = 'CK_RESERVATION_ROOM_StayDates'
      AND parent_object_id = OBJECT_ID('dbo.RESERVATION_ROOM')
)
BEGIN
    ALTER TABLE dbo.RESERVATION_ROOM
    ADD CONSTRAINT CK_RESERVATION_ROOM_StayDates
    CHECK (CheckOutDate > CheckInDate);
END
GO

-- 2. Actual check-out cannot be earlier than actual check-in (both may be NULL until they happen)
IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE name = 'CK_RESERVATION_ROOM_ActualTimes'
      AND parent_object_id = OBJECT_ID('dbo.RESERVATION_ROOM')
)
BEGIN
    ALTER TABLE dbo.RESERVATION_ROOM
    ADD CONSTRAINT CK_RESERVATION_ROOM_ActualTimes
    CHECK (ActualCheckIn IS NULL OR ActualCheckOut IS NULL OR ActualCheckOut > ActualCheckIn);
END
GO
