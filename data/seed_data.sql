USE GSHG;
GO

-- 1. HOTEL                                              
INSERT INTO HOTEL
    (HotelName, Address, City, Country, Phone, Email, CheckInTime, CheckInDeadlineTime)
VALUES
('GSHG Kuala Lumpur', '12 Jalan Sultan Ismail', 'Kuala Lumpur', 'Malaysia', '+603-2201-1000', 'kl@gshg.example', '14:00', '18:00'),
('GSHG Singapore', '25 Orchard Road', 'Singapore', 'Singapore', '+65-6200-2000', 'sg@gshg.example', '14:00', '18:00'),
('GSHG Bangkok', '99 Sukhumvit Road', 'Bangkok', 'Thailand', '+66-2-555-3000', 'bkk@gshg.example', '14:00', '18:00'),
('GSHG Jakarta', '45 Jalan Sudirman', 'Jakarta', 'Indonesia', '+62-21-5555-4000', 'jkt@gshg.example', '14:00', '18:00');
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
(2, 4, '404', 4, 0),
(3, 1, '101', 1, 0),
(3, 2, '201', 2, 0),
(3, 3, '301', 3, 0),
(3, 4, '401', 4, 0),
(4, 1, '101', 1, 0),
(4, 2, '201', 2, 0),
(4, 3, '301', 3, 0),
(4, 4, '401', 4, 0);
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
(2, 2, '2026-11-01', 240.00),
(3, 1, '2026-10-01', 160.00),
(3, 2, '2026-10-01', 240.00),
(3, 3, '2026-10-01', 330.00),
(3, 4, '2026-10-01', 470.00),
(4, 1, '2026-10-01', 140.00),
(4, 2, '2026-10-01', 210.00),
(4, 3, '2026-10-01', 300.00),
(4, 4, '2026-10-01', 430.00);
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
('Lily', 'Garcia', '2018-05-10', '+6012-111-1009', 'lily.garcia@example.com', 'I90123456'),   
('Leo',  'Garcia', '2025-06-01', '+6012-111-1010', 'leo.garcia@example.com',  'J01234567'),
('Somchai', 'Prasert', '1990-05-20', '+66-81-555-0101', 'somchai.prasert@example.com', 'T1234567'),
('Ayu', 'Lestari', '1993-09-14', '+62-812-555-0102', 'ayu.lestari@example.com', 'X2345678'),
('Emily', 'Carter', '1988-01-30', '+44-7700-900103', 'emily.carter@example.com', 'P3456789'),
('Arif', 'Lestari', '2016-08-02', NULL, NULL, 'X2345679');   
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
INSERT INTO RESERVATION
(
    GuestID, HotelID, RatePlanID, ReservationDate, ReservationStatus
)
VALUES
(1, 1, 1, '2026-09-20T10:15:00', 'Checked Out'),
(2, 2, 1, '2026-10-15T14:30:00', 'Cancelled'),
(3, 1, 2, '2026-11-01T09:00:00', 'Cancelled'),
(4, 2, 1, '2026-09-25T16:20:00', 'Cancelled'),
(5, 2, 3, '2026-10-20T11:45:00', 'Checked Out'),
(3, 1, 2, '2026-11-02T10:00:00', 'Cancelled'),
(6, 1, 1, '2026-12-01T09:00:00', 'Cancelled'),
(8, 2, 1, '2026-10-10T10:00:00', 'Cancelled'),
(6, 2, 2, '2026-09-28T09:00:00', 'Cancelled'),
(8, 2, 3, '2026-10-28T09:00:00', 'Cancelled'),
(1, 1, 1, '2026-11-20T09:00:00', 'Cancelled'),
(4, 1, 1, '2026-11-10T09:30:00', 'Confirmed'),
(5, 2, 3, '2026-11-18T13:00:00', 'Confirmed'),
(2, 1, 1, '2026-12-05T16:45:00', 'Pending'),
(6, 1, 1, '2026-11-05T10:00:00', 'Confirmed'),
(8, 1, 1, '2026-11-12T11:00:00', 'Confirmed'),
(3, 2, 1, '2026-11-20T09:00:00', 'Checked In'),
(11, 3, 1, '2026-09-30T09:00:00', 'Checked Out'),
(13, 3, 3, '2026-11-25T10:00:00', 'Confirmed'),
(11, 3, 1, '2026-11-05T09:00:00', 'Cancelled'),
(12, 4, 1, '2026-10-02T11:00:00', 'Checked Out'),
(13, 4, 2, '2026-11-10T09:00:00', 'Cancelled'),
(12, 4, 1, '2026-12-20T15:00:00', 'Pending');
GO


-- 8. RESERVATION_ROOM
INSERT INTO RESERVATION_ROOM
(
    ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate,
    ActualCheckIn, ActualCheckOut, RoomCharge, RequiresAccessibleRoom
)
VALUES
(1, 1, 1, '2026-10-05', '2026-10-08', '2026-10-05T14:10:00', '2026-10-08T11:00:00', 540.00, 0),
(1, 2, 2, '2026-10-05', '2026-10-08', '2026-10-05T14:20:00', '2026-10-08T11:05:00', 780.00, 1),
(2, 5, 1, '2026-12-10', '2026-12-12', NULL, NULL, 320.00, 0),
(3, 3, 3, '2026-11-04', '2026-11-07', NULL, NULL, 1050.00, 0),
(4, 6, 2, '2026-10-01', '2026-10-03', NULL, NULL, 460.00, 0),
(5, 7, 3, '2026-10-25', '2026-10-27', '2026-10-25T15:00:00', '2026-10-27T10:30:00', 640.00, 1),
(6, 1, 1, '2026-11-07', '2026-11-09', NULL, NULL, 380.00, 0),
(7, 2, 2, '2026-12-10', '2026-12-12', NULL, NULL, 550.00, 0),
(8, 8, 4, '2026-10-20', '2026-10-22', NULL, NULL, 900.00, 0),
(9, 5, 1, '2026-10-01', '2026-10-03', NULL, NULL, 300.00, 0),
(10, 6, 2, '2026-11-01', '2026-11-03', NULL, NULL, 480.00, 0),
(11, 3, 3, '2026-12-01', '2026-12-03', NULL, NULL, 700.00, 0),
(12, 4, 4, '2026-12-20', '2026-12-23', NULL, NULL, 1500.00, 0),
(13, 6, 2, '2026-12-15', '2026-12-17', NULL, NULL, 460.00, 0),
(14, 1, 1, '2027-01-10', '2027-01-12', NULL, NULL, 360.00, 0),
(15, 1, 1, '2026-11-15', '2026-11-17', NULL, NULL, 380.00, 0),
(16, 1, 1, '2026-12-01', '2026-12-03', NULL, NULL, 380.00, 0),
(17, 5, 1, '2026-12-28', '2026-12-30', '2026-12-28T15:10:00', NULL, 320.00, 0),
(18, 10, 2, '2026-10-12', '2026-10-15', '2026-10-12T14:20:00', '2026-10-15T10:50:00', 720.00, 0),
(19, 11, 3, '2026-12-18', '2026-12-21', NULL, NULL, 990.00, 0),
(20, 12, 4, '2026-11-20', '2026-11-22', NULL, NULL, 940.00, 0),
(21, 15, 3, '2026-10-16', '2026-10-19', '2026-10-16T14:40:00', '2026-10-19T10:30:00', 900.00, 0),
(22, 13, 1, '2026-11-28', '2026-11-30', NULL, NULL, 280.00, 0),
(23, 14, 2, '2027-01-05', '2027-01-08', NULL, NULL, 630.00, 0);
GO


-- 9. ROOM_OCCUPANT
INSERT INTO ROOM_OCCUPANT
    (ReservationRoomID, GuestID)
VALUES
(1, 1),
(2, 1),
(2, 2),
(3, 2),
(4, 3),
(4, 7),
(5, 4),
(6, 5),
(7, 3),
(8, 6),
(9, 8),
(10, 6),
(11, 8),
(12, 1),
(13, 4),
(13, 9),
(13, 10),
(14, 5),
(15, 2),
(16, 6),
(17, 8),
(18, 3),
(19, 11),
(20, 13),
(21, 11),
(22, 12),
(22, 14),
(23, 13),
(24, 12);
GO


-- 10. RESERVATION_CHANGE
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
 '2026-11-07', '2026-11-09', 1, 1, 0.00),

-- December change (reservation 19, Bangkok)
(20, '2026-12-01T10:00:00', '2026-12-15', '2026-12-18',
 '2026-12-18', '2026-12-21', 3, 3, 0.00);
GO


-- 11. CANCELLATION
INSERT INTO CANCELLATION
(
    ReservationID, CancellationDate, CancellationReason,
    CancellationCharge
)
VALUES
(3, '2026-11-03T18:00:00', 'Change of travel plans', 350.00),
(2, '2026-11-05T10:00:00', 'Change of travel plans', 0.00),
(6, '2026-11-06T14:00:00', 'Unexpected personal circumstances', 190.00),
(8, '2026-10-19T12:00:00', 'Change of travel plans', 450.00),
(20, '2026-11-19T10:00:00', 'Flight cancelled', 470.00);
GO


-- 12. NO_SHOW
INSERT INTO NO_SHOW
    (ReservationID, NoShowDate, NoShowCharge)
VALUES
(4,  '2026-10-01T18:30:00', 230.00),
(7,  '2026-12-10T18:30:00', 275.00),
(9,  '2026-10-01T18:30:00', 300.00),
(10, '2026-11-01T18:30:00', 180.00),
(11, '2026-12-01T18:30:00', 350.00),
(22, '2026-11-28T18:30:00', 280.00);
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
(2, 4, 'Per Person', 120.00, 1),
(3, 1, 'Per Person', 28.00, 1),
(3, 3, 'Per Room', 10.00, 1),
(4, 1, 'Per Person', 25.00, 1),
(4, 2, 'Per Reservation', 70.00, 1);
GO


-- 15. RESERVATION_SERVICE
INSERT INTO RESERVATION_SERVICE
(
    ReservationID, HotelServiceID, ReservationRoomID,
    PurchasedDateTime, Quantity, UnitPrice
)
VALUES
(1, 1, 1,    '2026-10-05T08:30:00', 2, 35.00),
(1, 2, NULL, '2026-10-05T12:00:00', 1, 90.00),
(5, 6, 6,    '2026-10-26T16:00:00', 1, 120.00),
(12, 1, 13,   '2026-12-20T08:00:00', 3, 35.00),
(12, 2, NULL, '2026-12-19T10:00:00', 1, 90.00),
(13, 6, 14,   '2026-12-16T15:00:00', 1, 120.00),
(13, 4, 14,   '2026-12-15T20:00:00', 2, 30.00),
(15, 1, 16,   '2026-11-15T08:30:00', 2, 35.00),
(15, 3, 16,   '2026-11-15T09:00:00', 1, 15.00),
(14, 3, 15,   '2026-12-06T10:00:00', 2, 15.00),
(18, 7, 19,   '2026-10-13T08:00:00', 3, 28.00),
(21, 9, 22,   '2026-10-17T08:00:00', 2, 25.00);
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
(2, 2, 2, 15.00),
(3, 1, 3, 40.00),
(3, 2, 2, 15.00),
(4, 1, 3, 35.00),
(4, 2, 2, 12.00);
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
(4, '2026-10-10T09:00:00', '2026-10-12T17:00:00', '2026-10-12T15:30:00', 'Air-conditioning repair', 'Completed'),
(8, '2026-11-20T08:00:00', '2026-11-25T18:00:00', NULL, 'Bathroom pipe replacement', 'In Progress'),
(3, '2026-09-01T09:00:00', '2026-09-02T17:00:00','2026-09-02T16:00:00', 'Door lock replacement', 'Completed'),
(3, '2026-12-23T08:00:00', '2027-01-05T17:00:00', NULL, 'Carpet replacement', 'In Progress'),
(2, '2027-01-15T09:00:00', '2027-01-17T17:00:00', NULL, 'Elevator access repair', 'Scheduled'),
(16, '2026-11-03T09:00:00', '2026-11-04T17:00:00', '2026-11-04T15:00:00', 'Plumbing inspection', 'Completed');
GO


-- 20. BILL
INSERT INTO BILL
    (ReservationID, BillDate, BillStatus)
VALUES
(1, '2026-10-08T11:15:00', 'Paid'),
(5, '2026-10-27T10:45:00', 'Partially Paid'),
(18, '2026-10-15T11:00:00', 'Paid'),
(21, '2026-10-19T10:45:00', 'Paid');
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
(2, 'Extra Item', 'Extra bed', 1, 45.00, 45.00),
(3, 'Room', 'Deluxe room - 3 nights', 3, 240.00, 720.00),
(3, 'Service', 'Breakfast', 3, 28.00, 84.00),
(4, 'Room', 'Family room - 3 nights', 3, 300.00, 900.00),
(4, 'Service', 'Breakfast for two', 2, 25.00, 50.00),
(4, 'Discount', 'Child reduced rate', 1, -90.00, -90.00);
GO


-- 22. PAYMENT
INSERT INTO PAYMENT
(
    BillID, PaymentDate, PaymentAmount,
    PaymentMethod, PaymentType, ReferenceNo
)
VALUES
(1, '2026-10-05T10:00:00', 800.00, 'Credit Card', 'Payment', 'GSHG-PAY-1001'),
(1, '2026-10-08T11:10:00', 630.00, 'Debit Card', 'Payment', 'GSHG-PAY-1002'),
(2, '2026-10-25T15:10:00', 500.00, 'Online Transfer', 'Payment', 'GSHG-PAY-1003'),
(2, '2026-10-27T10:40:00', 50.00, 'Credit Card', 'Refund', 'GSHG-REF-1004'),
(3, '2026-10-15T10:55:00', 804.00, 'Credit Card', 'Payment', 'GSHG-PAY-1005'),
(4, '2026-10-16T14:45:00', 500.00, 'Credit Card', 'Payment', 'GSHG-PAY-1006'),
(4, '2026-10-19T10:40:00', 360.00, 'Debit Card', 'Payment', 'GSHG-PAY-1007');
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
