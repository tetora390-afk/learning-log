DROP TABLE IF EXISTS tableau.days_reaction;
CREATE TABLE tableau.days_reaction AS
WITH dup_inq AS (
  SELECT  -- 反響重複削除&整形
    inquiry_id, customer_id, 
    TO_DATE(inquiry_datetime, 'YYYY/MM/DD') AS date,
	UPPER(media_code) AS media_code,
	inquiry_channel, property_id,
  ROW_NUMBER () OVER (PARTITION BY inquiry_id, customer_id, inquiry_datetime, media_code, inquiry_channel, property_id) AS dup_num
  FROM practice.inquiries
)
  SELECT -- 媒体・日付ごとの反響数
    i.date, m.media_id, mm.media_name, COUNT(*) AS reaction
  FROM dup_inq i
  LEFT JOIN practice.media_map m ON i.media_code = m.media_code
  LEFT JOIN practice.media_master mm ON m.media_id =mm.media_id
  WHERE dup_num = 1
    AND date >= date '2026-12-1'
  GROUP BY i.date, m.media_id, mm.media_name