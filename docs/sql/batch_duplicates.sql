SELECT gtin, serial_number, COUNT(*) AS occurrences
FROM serialization_events
WHERE year = '2026' AND month = '12' AND day = '21'
GROUP BY gtin, serial_number
HAVING COUNT(*) > 1;