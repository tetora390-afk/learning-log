DROP VIEW IF EXISTS practice.media_interval_inq_to_cont;
CREATE VIEW practice.media_interval_inq_to_cont AS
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
), day_interval_inq AS (
  SELECT
    customer_id, media_name, 
	ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY inquiry_datetime) AS first_inq_num,
	negotiation_date - inquiry_datetime AS day_interval,
	con_num
  FROM first_day_inq
  WHERE first_date_num = 1
  -------------------- 顧客ごとに一つのデータにする
), only_customer_day_interval AS (
  SELECT
    customer_id, media_name, day_interval,
	CASE WHEN con_num IS NULL THEN '未成約'
	     WHEN con_num = 1 THEN '成約'
		 ELSE '不正な値です' 
	END AS status
  FROM day_interval_inq
  WHERE first_inq_num = 1
)
SELECT
  COALESCE(c.media_name, '媒体不明') AS media_name, c.status,
  PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY day_interval)::NUMERIC AS median_day_interval,
  COUNT(*) AS cnt_all,
  COUNT(*) FILTER (WHERE day_interval <= 5) AS cnt_below_5,
  COUNT(*) FILTER (WHERE day_interval <= 10 AND day_interval > 5) AS cnt_between_6_and_10,
  COUNT(*) FILTER (WHERE day_interval <= 15 AND day_interval > 10) AS cnt_between_10_and_15,
  COUNT(*) FILTER (WHERE day_interval <= 20 AND day_interval > 15) AS cnt_between_15_and_20,
  COUNT(*) FILTER (WHERE day_interval > 20) AS cnt_over_21
FROM only_customer_day_interval c
GROUP BY c.media_name, c.status

 /* 注意
    :複数回同じ顧客が反響から成約、または商談までいった場合(今回はない)は、最初の成約までの日数と反響の媒体を用いている。
	 そのため、反響率の計算等を扱いたいは途中表を用いること。
    :商談->反響->商談のばあいは、初回の商談からではなく反響からの日数を計算している。
 */