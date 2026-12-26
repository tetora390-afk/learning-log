DROP VIEW IF EXISTS practice.v_properties_vacant_units;
CREATE VIEW practice.v_properties_vacant_units AS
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
), recent_vacant_unit AS (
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
  -------------------------
), city_layout_rent as (
  SELECT -- 市区・間取りごとの賃料中央値
    p.city, NORMALIZE(TRIM(u.layout), NFKC) AS layout,
	PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY u.rent)::INTEGER AS median_rent
  FROM practice.properties p
  INNER JOIN practice.units u ON p.property_id = u.property_id
  GROUP BY p.city, NORMALIZE(TRIM(u.layout), NFKC)
  -------------------------
), now_not_cont_unit AS (
  SELECT *, -- 物件ごとの直近の契約までの期間
         ROW_NUMBER() OVER (PARTITION BY property_id ORDER BY last_date DESC) AS new_num -- 終了日が最新(一番最近に空室になった)のところ順
  FROM recent_vacant_unit
  WHERE status = '現在契約なし'
), now_cont_units AS (
  SELECT *, -- 物件ごとの直近の空白期間(現在契約あり)
         ROW_NUMBER() OVER (PARTITION BY property_id ORDER BY start_date DESC) AS new_num -- 直近の契約の開始日順
  FROM recent_vacant_unit
  WHERE status = '過去空室期間あり'
), not_unit AS (
  SELECT -- 今回は存在しないが、物件単位で、空白期間のある部屋が存在しない場合にも対応する
    *,
	ROW_NUMBER() OVER (PARTITION BY property_id ORDER BY start_date DESC) AS new_num -- 直近の部屋情報は示す
  FROM recent_vacant_unit
  -------------------------
), properties_table AS (
  SELECT
    b.property_id, 
	COALESCE(nc.unit_id, cu.unit_id, nu.unit_id) AS unit_id,
	COALESCE(nc.city, cu.city, nu.city) AS city,
	COALESCE(nc.layout, cu.layout, nu.layout) AS layout,
	COALESCE(nc.status, cu.status, nu.status) AS status,
	COALESCE(nc.rent, cu.rent, nu.rent) AS rent, 
    COALESCE(nc.vacancy_period, cu.vacancy_period, nu.vacancy_period) AS vacancy_period
  FROM base b
  INNER JOIN not_unit nu ON b.property_id = nu.property_id AND b.unit_id = nu.unit_id AND nu.new_num = 1
  LEFT JOIN now_not_cont_unit nc ON b.property_id = nc.property_id AND nc.new_num = 1
  LEFT JOIN now_cont_units cu on b.property_id = cu.property_id AND cu.new_num = 1
)
SELECT
  p.property_id, p.unit_id, p.city, p.layout, p.status, p.rent, p.vacancy_period,
  p.rent - r.median_rent AS difference
  FROM properties_table p
  INNER JOIN city_layout_rent r ON p.city = r.city AND p.layout = r.layout
  /* 注意
     基準日時点で契約中の場合、契約終了日・解約日順で、契約中の場合は契約開始日順で統計している
     今回のデータでは契約が1件もない部屋がないため'現在契約中かつ過去契約なし'とまとめて表記している
     現在契約していない部屋が複数ある物件は直近に空室になった部屋で示している
	 また、物件数128件に対して64件はこれらに該当しているため、半数の物件では経過日数の値以上の部屋が現在も空いている可能性がある
	 詳しいデータを扱いたい場合は、こちらの物件別表ではなく部屋別表を扱う*/