-- =====================================================================
-- GSHG - seed_data.sql   (run AFTER create_tables.sql, on empty tables)
-- Rows marked -- FIXED / -- ADDED differ from the previous seed file.
-- =====================================================================
USE GSHG;
GO

-- 1. HOTEL                                              -- FIXED: + CheckInTime, CheckInDeadlineTime
INSERT INTO HOTEL
    (HotelName, Address, City, Country, Phone, Email, CheckInTime, CheckInDeadlineTime)
VALUES
('GSHG Kuala Lumpur', '12 Jalan Sultan Ismail', 'Kuala Lumpur', 'Malaysia', '+603-2201-1000', 'kl@gshg.example', '14:00', '18:00'),
('GSHG Johor Bahru', '25 Jalan Wong Ah Fook', 'Johor Bahru', 'Malaysia', '+607-330-2000', 'jb@gshg.example', '14:00', '18:00');
GO


-- 2. ROOM_CATEGORY
INSERT INTO ROOM_CATEGORY
    (CategoryName, MaxOccupancy, Description)
VALUES
('Standard', 2, 'Standard room suitable for one or two guests'),
('Deluxe', 2, 'Larger room with upgraded facilities'),
('Family', 4, 'Room suitable for families'),
('Suite', 3, 'Premium suite with separate living area');
GO


-- 3. ROOM
INSERT INTO ROOM
    (HotelID, RoomCategoryID, RoomNumber, FloorNumber, IsAccessible)
VALUES
(1, 1, '101', 1, 0),
(1, 2, '201', 2, 1),
(1, 3, '301', 3, 0),
(1, 4, '401', 4, 0),
(2, 1, '101', 1, 0),
(2, 2, '202', 2, 0),
(2, 3, '303', 3, 1),
(2, 4, '404', 4, 0);
GO


-- 4. ROOM_RATE
INSERT INTO ROOM_RATE
    (HotelID, RoomCategoryID, RateDate, NightlyRate)
VALUES
(1, 1, '2026-10-01', 180.00),
(1, 2, '2026-10-01', 260.00),
(1, 3, '2026-10-01', 350.00),
(1, 4, '2026-10-01', 500.00),
(2, 1, '2026-10-01', 150.00),
(2, 2, '2026-10-01', 230.00),
(2, 3, '2026-10-01', 320.00),
(2, 4, '2026-10-01', 450.00),
(1, 1, '2026-11-01', 190.00),
(1, 2, '2026-11-01', 275.00),
(2, 1, '2026-11-01', 160.00),
(2, 2, '2026-11-01', 240.00);
GO


-- 5. GUEST
INSERT INTO GUEST
    (FirstName, LastName, DateOfBirth, Phone, Email, PassportNo)
VALUES
('Aiman', 'Rahman', '1998-04-12', '+6012-111-1001', 'aiman.rahman@example.com', 'A12345678'),
('Mei', 'Tan', '1995-08-23', '+6012-111-1002', 'mei.tan@example.com', 'B23456789'),
('Daniel', 'Lim', '1989-02-14', '+6012-111-1003', 'daniel.lim@example.com', 'C34567890'),
('Sofia', 'Garcia', '1992-11-30', '+6012-111-1004', 'sofia.garcia@example.com', 'D45678901'),
('Nur', 'Aisyah', '2001-06-05', '+6012-111-1005', 'nur.aisyah@example.com', 'E56789012'),
('Raj', 'Kumar', '1985-09-17', '+6012-111-1006', 'raj.kumar@example.com', 'F67890123'),
('Chloe', 'Wong', '2015-03-21', '+6012-111-1007', 'chloe.wong@example.com', 'G78901234'),
('Adam', 'Wong', '1987-12-09', '+6012-111-1008', 'adam.wong@example.com', 'H89012345'),
('Lily', 'Garcia', '2018-05-10', '+6012-111-1009', 'lily.garcia@example.com', 'I90123456'),   -- GuestID 9: child, reduced rate
('Leo',  'Garcia', '2025-06-01', '+6012-111-1010', 'leo.garcia@example.com',  'J01234567');   -- GuestID 10: infant
GO


-- 6. RATE_PLAN
INSERT INTO RATE_PLAN
(
    RatePlanName, CancellationHours, CancellationChargeRule,
    NoShowChargeRule, NoShowCharge
)
VALUES
('Flexible', 48, 'No charge when cancelled at least 48 hours before check-in; otherwise first night charge', 'Charge first night', NULL),
('Non-refundable', 0, 'No refund after booking confirmation', 'Charge full stay', NULL),
('Corporate', 24, 'Charge 50 percent of first night when cancelled within 24 hours', 'Charge first night', 180.00);
GO


-- 7. RESERVATION
-- Statuses: Pending, Confirmed, Checked In, Checked Out, Cancelled.
-- FIXED: reservations 2, 6, 8 have a CANCELLATION row  -> 'Cancelled' (were 'Confirmed').
-- FIXED: no-show reservations 4, 7, 9, 10, 11          -> 'Cancelled' (were 'No-show'); they keep a NO_SHOW row.
-- ADDED: reservations 12-14 so Confirmed / Pending queries still return rows.
INSERT INTO RESERVATION
(
    GuestID, HotelID, RatePlanID, ReservationDate, ReservationStatus
)
VALUES
-- Original reservations
(1, 1, 1, '2026-09-20T10:15:00', 'Checked Out'),   -- 1
(2, 2, 1, '2026-10-15T14:30:00', 'Cancelled'),     -- 2
(3, 1, 2, '2026-11-01T09:00:00', 'Cancelled'),     -- 3
(4, 2, 1, '2026-09-25T16:20:00', 'Cancelled'),     -- 4 (no-show)
(5, 2, 3, '2026-10-20T11:45:00', 'Checked Out'),   -- 5
(3, 1, 2, '2026-11-02T10:00:00', 'Cancelled'),     -- 6

-- Additional no-show reservations
(6, 1, 1, '2026-12-01T09:00:00', 'Cancelled'),     -- 7 (no-show)
(8, 2, 1, '2026-10-10T10:00:00', 'Cancelled'),     -- 8
(6, 2, 1, '2026-09-28T09:00:00', 'Cancelled'),     -- 9 (no-show)
(8, 2, 1, '2026-10-28T09:00:00', 'Cancelled'),     -- 10 (no-show)
(1, 1, 1, '2026-11-20T09:00:00', 'Cancelled'),     -- 11 (no-show)

-- ADDED: live reservations
(4, 1, 1, '2026-11-10T09:30:00', 'Confirmed'),     -- 12
(5, 2, 3, '2026-11-18T13:00:00', 'Confirmed'),     -- 13
(2, 1, 1, '2026-12-05T16:45:00', 'Pending');
GO


-- 8. RESERVATION_ROOM   (FIXED: ExtraBedRequired and BabyCotRequired columns removed)
INSERT INTO RESERVATION_ROOM
(
    ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate,
    ActualCheckIn, ActualCheckOut, RoomCharge, RequiresAccessibleRoom
)
VALUES
-- Original room assignments
(1, 1, 1, '2026-10-05', '2026-10-08', '2026-10-05T14:10:00', '2026-10-08T11:00:00', 540.00, 0),   -- RR1
(1, 2, 2, '2026-10-05', '2026-10-08', '2026-10-05T14:20:00', '2026-10-08T11:05:00', 780.00, 1),   -- RR2
(2, 5, 1, '2026-12-10', '2026-12-12', NULL, NULL, 320.00, 0),                                     -- RR3
(3, 3, 3, '2026-11-04', '2026-11-07', NULL, NULL, 1050.00, 0),                                    -- RR4
(4, 6, 2, '2026-10-01', '2026-10-03', NULL, NULL, 460.00, 0),                                     -- RR5
(5, 7, 3, '2026-10-25', '2026-10-27', '2026-10-25T15:00:00', '2026-10-27T10:30:00', 640.00, 1),   -- RR6
(6, 1, 1, '2026-11-07', '2026-11-09', NULL, NULL, 380.00, 0),                                     -- RR7
(7, 2, 2, '2026-12-10', '2026-12-12', NULL, NULL, 550.00, 0),                                     -- RR8
(8, 8, 4, '2026-10-20', '2026-10-22', NULL, NULL, 900.00, 0),                                     -- RR9
(9, 5, 1, '2026-10-01', '2026-10-03', NULL, NULL, 300.00, 0),                                     -- RR10
(10, 6, 2, '2026-11-01', '2026-11-03', NULL, NULL, 480.00, 0),                                    -- RR11
(11, 3, 3, '2026-12-01', '2026-12-03', NULL, NULL, 700.00, 0),                                    -- RR12
-- ADDED
(12, 4, 4, '2026-12-20', '2026-12-23', NULL, NULL, 1500.00, 0),                                   -- RR13
(13, 6, 2, '2026-12-15', '2026-12-17', NULL, NULL, 460.00, 0),                                    -- RR14
(14, 1, 1, '2027-01-10', '2027-01-12', NULL, NULL, 360.00, 0);                                    -- RR15
GO


-- 9. ROOM_OCCUPANT   (FIXED: GuestType column removed; age band is derived from DateOfBirth)
INSERT INTO ROOM_OCCUPANT
    (ReservationRoomID, GuestID)
VALUES
(1, 1),
(2, 1),
(2, 2),
(3, 2),
(4, 3),
(4, 7),     -- Chloe Wong, born 2015: child (reduced rate)
(5, 4),
(6, 5),

-- Additional occupants
(7, 3),
(8, 6),
(9, 8),
(10, 6),
(11, 8),
(12, 1),

-- ADDED
(13, 4),
(14, 5),
(15, 2),
(13, 9),     -- Lily Garcia (child) in the Suite of reservation 12
(13, 10);   -- Leo Garcia (infant)
GO


-- 10. RESERVATION_CHANGE
-- FIXED: change dates now fall after the reservation was made and before any cancellation.
-- FIXED: price difference for the Deluxe -> Family change = (320 - 230) x 2 nights = 180.
INSERT INTO RESERVATION_CHANGE
(
    ReservationRoomID, ChangeDate, OriginalCheckInDate,
    OriginalCheckOutDate, NewCheckInDate, NewCheckOutDate,
    OriginalRoomCategoryID, NewRoomCategoryID, PriceDifference
)
VALUES
-- November change (reservation 2, cancelled later on 5 Nov)
(3, '2026-11-03T12:00:00', '2026-12-08', '2026-12-10',
 '2026-12-10', '2026-12-12', 1, 1, 0.00),

-- October change
(6, '2026-10-22T09:30:00', '2026-10-24', '2026-10-26',
 '2026-10-25', '2026-10-27', 2, 3, 180.00),

-- November change (reservation 6, cancelled later on 6 Nov)
(7, '2026-11-04T10:00:00', '2026-11-05', '2026-11-07',
 '2026-11-07', '2026-11-09', 1, 1, 0.00);
GO


-- 11. CANCELLATION
-- FIXED: reservations 6 and 8 were cancelled less than 48 hours before check-in,
-- so the charge is the first night (190.00 and 450.00) instead of 0.00.
INSERT INTO CANCELLATION
(
    ReservationID, CancellationDate, CancellationReason,
    CancellationCharge
)
VALUES
(3, '2026-11-03T18:00:00', 'Change of travel plans', 350.00),
(2, '2026-11-05T10:00:00', 'Change of travel plans', 0.00),
(6, '2026-11-06T14:00:00', 'Unexpected personal circumstances', 190.00),
(8, '2026-10-19T12:00:00', 'Change of travel plans', 450.00);
GO


-- 12. NO_SHOW   (FIXED: linked to ReservationID; recorded after the 18:00 deadline on check-in day)
INSERT INTO NO_SHOW
    (ReservationID, NoShowDate, NoShowCharge)
VALUES
(4,  '2026-10-01T18:30:00', 230.00),
(7,  '2026-12-10T18:30:00', 275.00),
(9,  '2026-10-01T18:30:00', 150.00),
(10, '2026-11-01T18:30:00', 240.00),
(11, '2026-12-01T18:30:00', 350.00);
GO


-- 13. SERVICE
INSERT INTO SERVICE
    (ServiceName, ServiceType)
VALUES
('Breakfast', 'Food and Beverage'),
('Airport Transfer', 'Transportation'),
('Parking', 'Facility'),
('Spa Treatment', 'Wellness');
GO


-- 14. HOTEL_SERVICE
INSERT INTO HOTEL_SERVICE
    (HotelID, ServiceID, ChargingBasis, UnitPrice, IsActive)
VALUES
(1, 1, 'Per Person', 35.00, 1),
(1, 2, 'Per Reservation', 90.00, 1),
(1, 3, 'Per Room', 15.00, 1),
(2, 1, 'Per Person', 30.00, 1),
(2, 3, 'Per Room', 12.00, 1),
(2, 4, 'Per Person', 120.00, 1);
GO


-- 15. RESERVATION_SERVICE   (FIXED: + PurchasedDateTime; ServiceCharge is computed, so it is not inserted)
INSERT INTO RESERVATION_SERVICE
(
    ReservationID, HotelServiceID, ReservationRoomID,
    PurchasedDateTime, Quantity, UnitPrice
)
VALUES
(1, 1, 1,    '2026-10-05T08:30:00', 2, 35.00),
(1, 2, NULL, '2026-10-05T12:00:00', 1, 90.00),
(5, 6, 6,    '2026-10-26T16:00:00', 1, 120.00);
GO


-- 16. EXTRA_ITEM
INSERT INTO EXTRA_ITEM
    (ItemName, ItemType)
VALUES
('Extra Bed', 'Bedding'),
('Baby Cot', 'Bedding');
GO


-- 17. HOTEL_EXTRA_ITEM
INSERT INTO HOTEL_EXTRA_ITEM
    (HotelID, ExtraItemID, AvailableQuantity, UnitCharge)
VALUES
(1, 1, 5, 50.00),
(1, 2, 3, 20.00),
(2, 1, 4, 45.00),
(2, 2, 2, 15.00);
GO


-- 18. RESERVATION_ROOM_EXTRA
INSERT INTO RESERVATION_ROOM_EXTRA
    (ReservationRoomID, HotelExtraItemID, Quantity, UnitPrice)
VALUES
(4, 1, 1, 50.00),
(4, 2, 1, 20.00),
(6, 3, 1, 45.00);
GO


-- 19. ROOM_MAINTENANCE
INSERT INTO ROOM_MAINTENANCE
(
    RoomID, MaintenanceStartDate, ExpectedCompletionDate,
    ActualCompletionDate, MaintenanceReason, MaintenanceStatus
)
VALUES
(4, '2026-10-10T09:00:00', '2026-10-12T17:00:00',
 '2026-10-12T15:30:00', 'Air-conditioning repair', 'Completed'),
(8, '2026-11-20T08:00:00', '2026-11-25T18:00:00',
 NULL, 'Bathroom pipe replacement', 'In Progress'),
(3, '2026-09-01T09:00:00', '2026-09-02T17:00:00',
 '2026-09-02T16:00:00', 'Door lock replacement', 'Completed');
GO


-- 20. BILL
INSERT INTO BILL
    (ReservationID, BillDate, BillStatus)
VALUES
(1, '2026-10-08T11:15:00', 'Paid'),
(5, '2026-10-27T10:45:00', 'Partially Paid');
GO


-- 21. BILL_LINE
INSERT INTO BILL_LINE
(
    BillID, LineType, Description, Quantity, UnitPrice, LineAmount
)
VALUES
(1, 'Room', 'Standard room - 3 nights', 3, 180.00, 540.00),
(1, 'Room', 'Deluxe room - 3 nights', 3, 260.00, 780.00),
(1, 'Service', 'Breakfast for two', 2, 35.00, 70.00),
(1, 'Service', 'Airport transfer', 1, 90.00, 90.00),
(1, 'Discount', 'Promotional discount', 1, -50.00, -50.00),
(2, 'Room', 'Family room - 2 nights', 2, 320.00, 640.00),
(2, 'Service', 'Spa treatment', 1, 120.00, 120.00),
(2, 'Extra Item', 'Extra bed', 1, 45.00, 45.00);
GO


-- 22. PAYMENT
-- FIXED: bill 1 totals 1430.00 (after the 50.00 discount); second payment 680.00 -> 630.00 so it is not overpaid.
INSERT INTO PAYMENT
(
    BillID, PaymentDate, PaymentAmount,
    PaymentMethod, PaymentType, ReferenceNo
)
VALUES
(1, '2026-10-05T10:00:00', 800.00, 'Credit Card', 'Payment', 'GSHG-PAY-1001'),
(1, '2026-10-08T11:10:00', 630.00, 'Debit Card', 'Payment', 'GSHG-PAY-1002'),
(2, '2026-10-25T15:10:00', 500.00, 'Online Transfer', 'Payment', 'GSHG-PAY-1003'),
(2, '2026-10-27T10:40:00', 50.00, 'Credit Card', 'Refund', 'GSHG-REF-1004');
GO


-- PREVIEW THE DATA
SELECT * FROM HOTEL;
SELECT * FROM ROOM_CATEGORY;
SELECT * FROM ROOM;
SELECT * FROM ROOM_RATE;
SELECT * FROM GUEST;
SELECT * FROM RATE_PLAN;
SELECT * FROM RESERVATION;
SELECT * FROM RESERVATION_ROOM;
SELECT * FROM ROOM_OCCUPANT;
SELECT * FROM RESERVATION_CHANGE;
SELECT * FROM CANCELLATION;
SELECT * FROM NO_SHOW;
SELECT * FROM SERVICE;
SELECT * FROM HOTEL_SERVICE;
SELECT * FROM RESERVATION_SERVICE;
SELECT * FROM EXTRA_ITEM;
SELECT * FROM HOTEL_EXTRA_ITEM;
SELECT * FROM RESERVATION_ROOM_EXTRA;
SELECT * FROM ROOM_MAINTENANCE;
SELECT * FROM BILL;
SELECT * FROM BILL_LINE;
SELECT * FROM PAYMENT;
GO


-- VERIFY ROW COUNTS IN ALL 22 TABLES
SELECT 'HOTEL' AS TableName, COUNT(*) AS TotalRows FROM HOTEL
UNION ALL SELECT 'ROOM_CATEGORY', COUNT(*) FROM ROOM_CATEGORY
UNION ALL SELECT 'ROOM', COUNT(*) FROM ROOM
UNION ALL SELECT 'ROOM_RATE', COUNT(*) FROM ROOM_RATE
UNION ALL SELECT 'GUEST', COUNT(*) FROM GUEST
UNION ALL SELECT 'RATE_PLAN', COUNT(*) FROM RATE_PLAN
UNION ALL SELECT 'RESERVATION', COUNT(*) FROM RESERVATION
UNION ALL SELECT 'RESERVATION_ROOM', COUNT(*) FROM RESERVATION_ROOM
UNION ALL SELECT 'ROOM_OCCUPANT', COUNT(*) FROM ROOM_OCCUPANT
UNION ALL SELECT 'RESERVATION_CHANGE', COUNT(*) FROM RESERVATION_CHANGE
UNION ALL SELECT 'CANCELLATION', COUNT(*) FROM CANCELLATION
UNION ALL SELECT 'NO_SHOW', COUNT(*) FROM NO_SHOW
UNION ALL SELECT 'SERVICE', COUNT(*) FROM SERVICE
UNION ALL SELECT 'HOTEL_SERVICE', COUNT(*) FROM HOTEL_SERVICE
UNION ALL SELECT 'RESERVATION_SERVICE', COUNT(*) FROM RESERVATION_SERVICE
UNION ALL SELECT 'EXTRA_ITEM', COUNT(*) FROM EXTRA_ITEM
UNION ALL SELECT 'HOTEL_EXTRA_ITEM', COUNT(*) FROM HOTEL_EXTRA_ITEM
UNION ALL SELECT 'RESERVATION_ROOM_EXTRA', COUNT(*) FROM RESERVATION_ROOM_EXTRA
UNION ALL SELECT 'ROOM_MAINTENANCE', COUNT(*) FROM ROOM_MAINTENANCE
UNION ALL SELECT 'BILL', COUNT(*) FROM BILL
UNION ALL SELECT 'BILL_LINE', COUNT(*) FROM BILL_LINE
UNION ALL SELECT 'PAYMENT', COUNT(*) FROM PAYMENT;
GO
