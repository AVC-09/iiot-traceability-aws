SELECT
  serial_number,
  from_iso8601_timestamp(timestamp) AS edge_time,
  from_unixtime(aws_ingest_timestamp / 1000.0) AS aws_time,
  date_diff('millisecond', from_iso8601_timestamp(timestamp), from_unixtime(aws_ingest_timestamp / 1000.0)) AS ingest_latency_ms
FROM serialization_events
WHERE year = '2026' AND month = '12' AND day = '21';