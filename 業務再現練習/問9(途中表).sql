DROP VIEW IF EXISTS practice.v_contract_interval;
CREATE VIEW practice.v_contract_interval AS
WITH clean_inq AS (
  SELECT inquiry_id, customer_id, 
         inquiry_datetime::DATE AS inquiry_datetime,
         UPPER(TRIM(media_code)) AS media_code, 
		 inquiry_channel, property_id,
         ROW_NUMBER() OVER (PARTITION BY inquiry_id, customer_id, inquiry_datetime, media_code, inquiry_channel, property_id) AS dup_num
  FROM practice.inquiries
), inq_base AS ( -- 媒体名結合、重複削除
  SELECT i.inquiry_id, i.customer_id, i.inquiry_datetime, m_mas.media_name, i.inquiry_channel, i.property_id
  FROM clean_inq i
  LEFT JOIN practice.media_map m_map ON i.media_code = m_map.media_code
  LEFT JOIN practice.media_master m_mas ON m_map.media_id = m_mas.media_id
  WHERE dup_num = 1
  -------------------- 成約ごとに番号を振って、その日付より前の商談はその番号として、同じ顧客の二回目の契約を分ける(今回は意味ないが)
), contract_concluded_num AS (
  SELECT -- 成約ごとに番号を振る
    customer_id, negotiation_date,
    ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY negotiation_date DESC) AS con_num, -- 成約番号
	LAG(negotiation_date) OVER (PARTITION BY customer_id ORDER BY negotiation_date) AS before_con_day -- 前回成約日
  FROM practice.negotiations
  WHERE result = '成約'
), last_day_neg AS (
  SELECT
    n.negotiation_id, n.inquiry_id, n.customer_id, n.negotiation_date, n.negotiation_type, n.staff_id, n.unit_id, n.result, c.before_con_day,
	c.con_num,-- 成約番号がない場合は成約まで行っていないため、その判定にも使う
	ROW_NUMBER() OVER (PARTITION BY n.customer_id, c.con_num ORDER BY n.negotiation_date DESC) AS last_date_num -- 成約ごと(最初・最後の未成約)の最終商談日ランク
  FROM practice.negotiations n
  -- 成約ごとの番号付け
  LEFT JOIN contract_concluded_num c ON n.customer_id = c.customer_id AND n.negotiation_date <= c.negotiation_date AND COALESCE(n.negotiation_date > before_con_day, TRUE)
 -------------------- 反響に結合させる
), first_day_inq AS (
  SELECT
    i.customer_id, i.media_name, i.inquiry_datetime, n.negotiation_date, n.con_num,
	ROW_NUMBER() OVER (PARTITION BY i.customer_id, n.con_num ORDER BY i.inquiry_datetime) AS first_date_num -- 成約ごとの最初の反響日ランク
  FROM inq_base i
  -- 商談まで行かなかった顧客は除外(商談が先にあってかつ、後で反響があった場合も、その後に商談がない場合は除外する)
  INNER JOIN last_day_neg n ON i.customer_id = n.customer_id AND i.inquiry_datetime <= n.negotiation_date 
                           AND COALESCE(i.inquiry_datetime > n.before_con_day, TRUE) AND n.last_date_num = 1
)
  SELECT
    customer_id, media_name,
	negotiation_date - inquiry_datetime AS day_interval,
	con_num
  FROM first_day_inq
  WHERE first_date_num = 1