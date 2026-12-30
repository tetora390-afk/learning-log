DROP TABLE IF EXISTS tableau.day_media_reaction;
CREATE TABLE tableau.day_media_reaction AS
WITH dup_inq AS (
  SELECT  -- 反響重複削除&整形
    inquiry_id, customer_id, 
    TO_DATE(inquiry_datetime, 'YYYY/MM/DD') AS date,
	UPPER(media_code) AS media_code,
	inquiry_channel, property_id,
  ROW_NUMBER () OVER (PARTITION BY inquiry_id, customer_id, inquiry_datetime, media_code, inquiry_channel, property_id) AS dup_num
  FROM practice.inquiries
), media_base AS (
  SELECT -- 媒体ごとの日付表
    m.media_id, m.media_name,
    GENERATE_SERIES(DATE '2025-01-01', DATE '2026-12-20', INTERVAL '1 day')::DATE AS days
  FROM practice.media_master m
), days_media_viewing_cost AS (
  SELECT -- 日付ごとの反響・コスト(月ごとの媒体の場合は日ごとに割る)
    m.media_id, m.media_name, m.days,
	COALESCE(a.clicks::NUMERIC, pm.page_views::NUMERIC / 
	                   CASE WHEN MAX(m.days) OVER (PARTITION BY DATE_TRUNC('month', m.days)) < (DATE_TRUNC('month', m.days) + INTERVAL '1 month' - INTERVAL '1 day')::DATE
					          OR MIN(m.days) OVER (PARTITION BY DATE_TRUNC('month', m.days)) > DATE_TRUNC('month', m.days)::DATE
					        THEN MAX(m.days) OVER (PARTITION BY DATE_TRUNC('month', m.days)) - MIN(m.days) OVER (PARTITION BY DATE_TRUNC('month', m.days)) + 1
							ELSE (DATE_TRUNC('month', m.days) + INTERVAL '1 month')::DATE - DATE_TRUNC('month', m.days)::DATE END) AS views,
    COALESCE(a.cost::NUMERIC, pm.fee::NUMERIC / ((DATE_TRUNC('month', m.days) + INTERVAL '1 month')::DATE - DATE_TRUNC('month', m.days)::DATE)) AS costs
  FROM media_base m
  LEFT JOIN practice.ad_daily a ON m.media_id = a.media_id AND m.days = TO_DATE(a.date, 'YYYYMMDD')::DATE
  LEFT JOIN practice.portal_monthly pm ON m.media_id = pm.media_id AND DATE_TRUNC('month', m.days)::DATE = TO_DATE(month, 'YYYY-MM')::DATE
), days_reaction AS (
  SELECT -- 媒体・日付ごとの反響数
    i.date, m.media_id, COUNT(*) AS reaction
  FROM dup_inq i
  LEFT JOIN practice.media_map m ON i.media_code = m.media_code
  WHERE dup_num = 1
  GROUP BY i.date, m.media_id
)
  SELECT -- 結合させる
    v.media_id, v.media_name, v.days, v.views, v.costs, COALESCE(r.reaction, 0) AS reaction
  FROM days_media_viewing_cost v
  LEFT JOIN days_reaction r ON v.days = r.date AND v.media_id = r.media_id