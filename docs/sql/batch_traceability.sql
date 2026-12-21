SELECT batch_id, gtin, status, COUNT(*) AS total_units
FROM serialization_events
WHERE year = '2026' AND month = '12' AND day = '21'
GROUP BY batch_id, gtin, status;