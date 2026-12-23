DROP VIEW IF EXISTS practice.v_stores_results;
CREATE VIEW practice.v_stores_results AS
---------------店舗・月別表作成
WITH month_make AS (
  SELECT (LEFT(inquiry_datetime,8 ) || 01)::DATE AS months
  FROM practice.inquiries 
  GROUP BY (LEFT(inquiry_datetime,8 ) || 01)::DATE
  ORDER BY (LEFT(inquiry_datetime,8 ) || 01)::DATE
), base as (
  SELECT s.store_id, s.store_name, m.months FROM practice.stores s
  CROSS JOIN month_make m
  UNION ALL
  SELECT '店舗不明', '店舗不明', months FROM month_make
  -------------店舗・月ごと反響数
), resp AS (
  SELECT (LEFT(i.inquiry_datetime,8 ) || 01)::DATE AS months,
         ROW_NUMBER() OVER (PARTITION BY i.inquiry_id, i.customer_id, i.inquiry_datetime, i.media_code, i.inquiry_channel, i.property_id
		                   ORDER BY i.inquiry_id) AS dup_num,
		 p.store_id
  FROM practice.inquiries i
  LEFT JOIN practice.properties p ON i.property_id = p.property_id --property_idがない(店舗が不明)の場合は別で残す
), c_resp AS (
  SELECT
  COALESCE(store_id, '店舗不明') AS store_id, months, COUNT(*) AS count_resp
  FROM resp
  WHERE dup_num = 1 --重複削除で件数10412
  GROUP BY store_id, months
  -------------店舗・月ごとの商談・成約数
), nego AS (--店舗は商談日時点での担当者の所属店舗で集計する
  SELECT MAKE_DATE(EXTRACT(YEAR FROM n.negotiation_date)::INT,EXTRACT(MONTH FROM n.negotiation_date)::INT,01) AS months,
         COALESCE(sa.store_id, p.store_id) AS store_id, n.result
  FROM practice.negotiations n
  --staff_idがNULLの場合は、商談部屋の物件の登録店舗
  LEFT JOIN practice.staff_assignments sa ON n.staff_id = sa.staff_id AND n.negotiation_date >= sa.from_date AND COALESCE(n.negotiation_date <= sa.to_date, TRUE)
  LEFT JOIN practice.units AS u ON n.unit_id = u.unit_id
  LEFT JOIN practice.properties AS p ON u.property_id = p.property_id
), c_nego AS (
  SELECT store_id, months,
         COUNT(*) AS count_nego,
         COUNT(*) FILTER (WHERE result = '成約') AS count_cont
  FROM nego
  GROUP BY store_id, months
  -------------結合させる
)
SELECT b.store_name, b.months,
       r.count_resp,
       ROUND(100.0 * n.count_nego / NULLIF(r.count_resp, '0'), 2) AS nego_per_resp,
       ROUND(100.0 * n.count_cont / NULLIF(n.count_nego, '0'), 2) AS cont_per_nego
FROM base b
LEFT JOIN c_resp r ON b.store_id = r.store_id AND b.months = r.months
LEFT JOIN c_nego n ON b.store_id = n.store_id AND b.months = n.months
ORDER BY b.store_id, b.months

  /*注意
    ・反響・商談ともに月ごとの件数を用いているため、月をまたいだ反響→商談は、商談の集計が次の月に入ることがある。
	・反響の店舗不明の件数が、全件10412(重複なし)に対して1258件、月平均約52件(店舗ごとに割って約10件)あるため、実際の商談率は多少下がる。
	・店舗ごとの商談データというより店舗として登録されている物件ごとの商談データに近い
        反響の店舗:物件を扱う店舗
        商談の店舗:実店舗、ない場合は相談部屋の物件を扱う店舗
    ・実店舗→その店の対応の成約
    ・相談部屋の物件を扱う店舗→その店の対応の成約ではない可能性
  */