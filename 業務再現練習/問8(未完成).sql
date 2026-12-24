
WITH lag_date AS (
  SELECT
    *, -- 件数ゼロ(契約が一度もない部屋)はないことを確認済
	-- 契約の種類ごとの新しい順でのランク付け
    ROW_NUMBER() OVER (PARTITION BY unit_id, contract_type  ORDER BY start_date DESC) AS new_num,
    start_date - (COALESCE(LAG(move_out_date) OVER (PARTITION BY unit_id ORDER BY start_date ),
                           LAG(end_date) OVER (PARTITION BY unit_id ORDER BY start_date )) + 1) AS difference,
	'2026-12-20'::DATE <= COALESCE(move_out_date, end_date) AS now_cont,
	COUNT(*) OVER (PARTITION BY unit_id) AS count_cont
  FROM practice.v_contract_master
  ORDER BY unit_id
), zero_units AS (
  SELECT -- 直近の空室期間0以外(新規契約)の部屋の表
    property_id, unit_id,
	difference
  FROM lag_date
  WHERE difference != 0
    AND new_num = 1
), having_units AS (
  SELECT -- 直近の空室期間0(更新)の部屋の表
    property_id, unit_id,
	difference
  FROM lag_date
  WHERE difference = 0
    AND new_num = 1
), now_not_unit AS (
  SELECT -- 契約中ではない部屋の表
    property_id, unit_id,
	'2026-12-20'::DATE - COALESCE(move_out_date, end_date) AS difference
  FROM lag_date
  WHERE NOT now_cont
), base AS (
  SELECT * FROM practice.units
)
  SELECT
    b.property_id,
    COALESCE(n.difference, z.difference, h.difference) AS difference
  FROM base b
  LEFT JOIN zero_units z ON b.unit_id = z.unit_id
  LEFT JOIN having_units h ON b.unit_id = h.unit_id
  LEFT JOIN now_not_unit n ON b.unit_id = n.unit_id