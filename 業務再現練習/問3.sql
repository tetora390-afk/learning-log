DROP VIEW IF EXISTS practice.v_media_month_table;
CREATE VIEW practice.v_media_month_table AS
WITH webs AS (
  SELECT--媒体別、日別から月別に変える。日付関数にする
    media_id,
    (LEFT(date, 6) || '01')::DATE AS top_month,
    SUM(clicks) AS m_clicks,--閲覧数
    SUM(cost) AS m_cost--広告費
  FROM practice.ad_daily
  GROUP BY media_id, (LEFT(date, 6) || '01')::DATE
), line_portal AS (
  SELECT--日付関数する
    (month || '/01')::DATE AS top_month,
	media_id,
	fee,--広告費
	page_views--閲覧数
  FROM practice.portal_monthly
), total_1 AS (
  SELECT--媒体別、日付別にする
    mas.media_id,
    mas.media_name,
	--1行にまとめる
    COALESCE(a.top_month, p.top_month) AS top_month,
	COALESCE(a.m_cost, p.fee) AS costs,
    COALESCE(a.m_clicks, p.page_views) AS views
  FROM practice.media_master mas
  FULL JOIN webs a ON mas.media_id = a.media_id
  FULL JOIN line_portal p ON mas.media_id = p.media_id
  --------------------------------------  「紹介・チラシ」の件数と反響率を割り出す
), dup_inq AS (--全行重複は反響数に影響があるため削除(時間まで一緒なのはありえない)
  SELECT inquiry_id, customer_id, inquiry_datetime, UPPER(media_code) AS media_code,--大文字に統一
         inquiry_channel, property_id,
         ROW_NUMBER() OVER (PARTITION BY inquiry_id, customer_id, inquiry_datetime, media_code, inquiry_channel, property_id
                           ORDER BY inquiry_id) AS dup_num
  FROM practice.inquiries
), resp AS (
  SELECT --media_codeがNULLはNULLとして残す(媒体不明の数も含めるため)
    map.media_id,
    (LEFT(inquiry_datetime,8) || '01')::DATE AS top_month,
    COUNT(*) AS responses --反響数
  FROM dup_inq i
  LEFT JOIN practice.media_map map ON i.media_code = map.media_code
  WHERE dup_num = 1
  GROUP BY map.media_id, (LEFT(i.inquiry_datetime,8) || '01')::DATE
  --------------------------------------　結合させる
), total_2 AS (
  SELECT --media_codeがNULLの列は'なし'とする
    COALESCE(t.media_id, 'なし') AS media_id, t.media_name, COALESCE(t.top_month, r.top_month) AS top_month, t.costs, t.views,
    r.responses
  FROM total_1 t
  --IDと月を合わせて結合、「紹介・チラシ」月はデータがないため、別枠で結合して行数を加える
  FULL JOIN resp r ON (t.top_month = r.top_month OR r.media_id = 'M08') AND t.media_id = r.media_id
  --------------------------------------　商談率・成約率を割り出す
), nego AS (
  SELECT
    COALESCE(m.media_id, 'なし') AS media_id,
    MAKE_DATE(EXTRACT(YEAR FROM n.negotiation_date)::INT, EXTRACT(MONTH FROM n.negotiation_date)::INT, 01) AS top_month,
    COUNT(*) AS count_neg,
	COUNT(*) FILTER (WHERE result = '成約') AS count_con
  FROM practice.negotiations n
  INNER JOIN dup_inq i ON n.inquiry_id = i.inquiry_id AND i.dup_num = 1
  LEFT JOIN practice.media_map m ON i.media_code = m.media_code
  GROUP BY m.media_id, MAKE_DATE(EXTRACT(YEAR FROM n.negotiation_date)::INT, EXTRACT(MONTH FROM n.negotiation_date)::INT, 01)
  -------------------------------------- 結合させる
)
SELECT
  t.media_id, t.media_name, t.top_month, t.costs, t.views, t.responses,
  COALESCE(n.count_neg, 0) AS negotiations, COALESCE(n.count_con, 0) AS contracted,
  ROUND(t.costs / NULLIF(t.responses, 0)::NUMERIC) AS cost_per_respo,
  ROUND(t.costs / NULLIF(n.count_con, 0)::NUMERIC) AS cost_per_concl
FROM total_2 t
LEFT JOIN nego n ON t.top_month = n.top_month AND t.media_id = n.media_id
ORDER BY t.media_id, t.top_month;