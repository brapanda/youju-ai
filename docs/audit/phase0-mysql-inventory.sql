-- MySQL 5.7 / DBeaver. Select the approved business schema in the navigator first.
-- Run with a SELECT-only reporting account, preferably on a replica/snapshot.
-- Returns metadata only. No listing records, account data, passwords or view definitions.
START TRANSACTION READ ONLY;

SELECT DATABASE() AS selected_schema, VERSION() AS sql_version,
       @@server_uuid AS instance_uuid, @@read_only AS instance_read_only,
       @@session.time_zone AS session_time_zone, UTC_TIMESTAMP() AS observed_at_utc;

SELECT TABLE_NAME, TABLE_TYPE, ENGINE, TABLE_ROWS AS estimated_rows,
       DATA_LENGTH AS data_bytes, INDEX_LENGTH AS index_bytes, TABLE_COLLATION
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME;

SELECT TABLE_NAME, ORDINAL_POSITION, COLUMN_NAME, COLUMN_TYPE,
       IS_NULLABLE, COLUMN_KEY, EXTRA
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME, ORDINAL_POSITION;

SELECT TABLE_NAME, INDEX_NAME, NON_UNIQUE, SEQ_IN_INDEX, COLUMN_NAME,
       SUB_PART, INDEX_TYPE, CARDINALITY AS estimated_distinct
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX;

ROLLBACK;

-- InnoDB TABLE_ROWS and CARDINALITY are estimates, not exact counts.
-- For tables approved for exact verification on a snapshot/replica:
-- SELECT /*+ MAX_EXECUTION_TIME(5000) */ COUNT(*) FROM `confirmed_table`;
-- Do not run generated COUNT(*) statements over every live production table.
--
-- After mapping transaction, status, close date, actual close price and unique
-- event key, use the following template on the validated transaction fact view.
-- Identifiers in angle brackets are placeholders, NOT presumed legacy fields.
-- EXPLAIN the bounded query first. Use a half-open period in the source timezone.
-- SELECT /*+ MAX_EXECUTION_TIME(5000) */
--   <transaction_kind>, <city>, DATE_FORMAT(<close_date>, '%Y-%m') AS period,
--   COUNT(*) AS row_count, COUNT(DISTINCT <event_key>) AS unique_events,
--   COUNT(<close_price>) AS priced_rows, MIN(<close_date>), MAX(<close_date>)
-- FROM <approved_fact_view>
-- WHERE <closed_predicate> AND <close_date> >= <start> AND <close_date> < <end>
-- GROUP BY <transaction_kind>, <city>, DATE_FORMAT(<close_date>, '%Y-%m');
-- Separately count NULL date/price, unknown statuses/currencies/rent periods,
-- duplicates and relistings; do not discard them silently from coverage reports.
