DROP VIEW IF EXISTS practice.v_units_vacant;
CREATE VIEW practice.v_units_vacant AS
WITH lag_date AS (
  SELECT
    *, -- 件数ゼロ(契約が一度もない部屋)はないことを確認済
	COALESCE(move_out_date, end_date) AS last_date,
	-- 契約の種類ごとの新しい順でのランク付け+全体のランク付け
    ROW_NUMBER() OVER (PARTITION BY unit_id, contract_type  ORDER BY COALESCE(move_out_date, end_date) DESC) AS new_num,
	ROW_NUMBER() OVER (PARTITION BY unit_id ORDER BY COALESCE(move_out_date, end_date) DESC) AS all_new_num, -- 直近の退去日順
    start_date - (COALESCE(LAG(move_out_date) OVER (PARTITION BY unit_id ORDER BY start_date ),
                           LAG(end_date) OVER (PARTITION BY unit_id ORDER BY start_date )) + 1) AS vacancy_period,
	'2026-12-20'::DATE <= COALESCE(move_out_date, end_date) AS now_cont,
	COUNT(*) OVER (PARTITION BY unit_id) AS count_cont
  FROM practice.v_contract_master
  -------------------------
), now_not_unit AS (
  SELECT -- 契約中ではない部屋の表
    property_id, unit_id, last_date, rent,
	'2026-12-20'::DATE - last_date AS vacancy_period
  FROM lag_date
  WHERE NOT now_cont
    AND all_new_num = 1
), new_contract_units AS (
  SELECT -- 直近の空室期間0以外(新規契約)の部屋の表
    property_id, unit_id, start_date, rent,
	vacancy_period
  FROM lag_date
  WHERE vacancy_period != 0
    AND new_num = 1
), continue_units AS (
  SELECT -- 直近の空室期間0(更新)の部屋の表
    property_id, unit_id, start_date, rent,
	vacancy_period
  FROM lag_date
  WHERE vacancy_period = 0
    AND new_num = 1
  -------------------------
), base AS (
  SELECT u.property_id, u.unit_id, u.rent, p.city, NORMALIZE(TRIM(u.layout), NFKC) AS layout
  FROM practice.units u
  INNER JOIN practice.properties p ON u.property_id = p.property_id
)
  SELECT -- 部屋ごとの直近の空室期間の表(これ単体でも物件ごとの平均空室期間等の集計にも使えるようにした)
    b.property_id, b.unit_id,
	CASE WHEN nn.vacancy_period IS NOT NULL THEN '現在契約なし'
	     WHEN nc.vacancy_period IS NOT NULL THEN '過去空室期間あり'
		 WHEN c.vacancy_period IS NOT NULL THEN '過去空室期間なし'
		 ELSE '現在契約中かつ過去契約なし' END AS status,
    COALESCE(nn.vacancy_period, nc.vacancy_period, c.vacancy_period) AS vacancy_period,
	COALESCE(nc.start_date, c.start_date) AS start_date,
	nn.last_date,
	b.rent, b.city, b.layout
  FROM base b
  LEFT JOIN new_contract_units nc ON b.unit_id = nc.unit_id
  LEFT JOIN continue_units c ON b.unit_id = c.unit_id
  LEFT JOIN now_not_unit nn ON b.unit_id = nn.unit_id
  
-- 注意：今回のデータでは契約が1件もない部屋がないため'現在契約中かつ過去契約なし'とまとめて表記している