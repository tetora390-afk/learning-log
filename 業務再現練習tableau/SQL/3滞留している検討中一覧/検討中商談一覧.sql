DROP TABLE IF EXISTS tableau.continued_negotiations;
CREATE TABLE tableau.continued_negotiations AS
WITH recent_rank_neg AS (
  SELECT -- 顧客ごとの最新の商談を探す＆商談が何日前か
    *,
	RANK() OVER (PARTITION BY customer_id ORDER BY negotiation_date DESC) AS recent_nego_rnk,
	DATE '2026-12-20' - negotiation_date AS nego_day_ago,
	CASE WHEN result = '成約' THEN 1
         WHEN result = '他社決定' THEN 2
  	   ELSE 3 END AS continued_num
  FROM tableau.store_neg
), cont_is_continued AS (
  SELECT -- 最新の日でまだ検討中かの判定数作成
    inquiry_id, customer_id, inquiry_channel, property_id, unit_id, inquiry_date, 
    store_name, staff_id, staff_name, role, negotiation_id, negotiation_date,
    nego_day_ago, result, continued_num,
	MIN(continued_num) OVER (PARTITION BY customer_id) AS is_continued_num
  FROM recent_rank_neg
  WHERE recent_nego_rnk = 1
)
SELECT
  inquiry_id, customer_id, inquiry_channel, property_id, unit_id, inquiry_date, 
  store_name, staff_id, staff_name, role, negotiation_id, negotiation_date,
  nego_day_ago, result
FROM cont_is_continued
WHERE is_continued_num = 3
  AND result = '検討中'