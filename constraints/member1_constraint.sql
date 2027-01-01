/*
 Member      : Member 1
 Item        : Constraint
 Purpose     : Stop impossible stay dates, impossible check-in / check-out times and unknown reservation statuses
 Business rule supported : A stay has at least one night; a guest cannot check out without checking in first;
                           "A reservation may be Pending, Confirmed, Checked In, Checked Out, or Cancelled"
 Approach    : CHECK constraints on RESERVATION_ROOM and RESERVATION. Each one is dropped first if it exists,
               so the script can be re-run and the latest version always applies.
 Justification : The overlap test used by the availability query, trigger and procedure
                 (existing.CheckInDate < new.CheckOutDate AND existing.CheckOutDate > new.CheckInDate)
                 only works when every stay has at least one night. Several queries look for an exact status
                 (M1-Q2, M1-Q5, M1-Q6), so a misspelt one would be missing from them without any error.
                 Each rule needs only the row being saved, so a CHECK is enough. The engine applies it to every
                 insert and update, so no application code can bypass it. A trigger would need more code for the same result.
 Depends on  : RESERVATION_ROOM, RESERVATION
*/

USE GSHG;
GO

-- 1. A stay must have at least one night
ALTER TABLE dbo.RESERVATION_ROOM DROP CONSTRAINT IF EXISTS CK_RESERVATION_ROOM_StayDates;
GO
ALTER TABLE dbo.RESERVATION_ROOM
ADD CONSTRAINT CK_RESERVATION_ROOM_StayDates
CHECK (CheckOutDate > CheckInDate);
GO

-- 2. An actual check-out needs an actual check-in, and must be later than it (both are NULL until they happen)
ALTER TABLE dbo.RESERVATION_ROOM DROP CONSTRAINT IF EXISTS CK_RESERVATION_ROOM_ActualTimes;
GO
ALTER TABLE dbo.RESERVATION_ROOM
ADD CONSTRAINT CK_RESERVATION_ROOM_ActualTimes
CHECK (ActualCheckOut IS NULL
       OR (ActualCheckIn IS NOT NULL AND ActualCheckOut > ActualCheckIn));
GO

-- 3. Only the five statuses in the case study are allowed
ALTER TABLE dbo.RESERVATION DROP CONSTRAINT IF EXISTS CK_RESERVATION_Status;
GO
ALTER TABLE dbo.RESERVATION
ADD CONSTRAINT CK_RESERVATION_Status
CHECK (ReservationStatus IN ('Pending', 'Confirmed', 'Checked In',
                             'Checked Out', 'Cancelled'));
GO
