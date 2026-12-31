DROP TABLE IF EXISTS tableau.vacant_units;
CREATE TABLE tableau.vacant_units AS
WITH cont_base AS (
  SELECT -- 直近の商談番号
    *,
    ROW_NUMBER() OVER (PARTITION BY unit_id ORDER BY COALESCE(move_out_date, end_date) DESC) AS recent_nego,
	DATE '2026-12-20' AS base_date -- 基準日
  FROM practice.v_contract_master
), not_cont_unit_base AS (
  SELECT -- 部屋ごとに直近の契約が基準日以前のみ結合
    u.property_id, u.unit_id, u.room_no, u.layout, u.area_sqm, u.rent, u.mgmt_fee,
    c.property_name, c.city, c.walk_min,  c.built_year, c.structure, c.store_id, c.store_name,
	COALESCE(c.move_out_date, c.end_date) AS last_cont_date, c.base_date
  FROM practice.units u
  INNER JOIN cont_base c ON u.unit_id = c.unit_id AND recent_nego = 1 AND COALESCE(move_out_date, end_date) < base_date
), not_cont_unit_inhold AS (
  SELECT -- 募集停止期間を結合
    u.property_id, u.unit_id, u.room_no, u.layout, u.area_sqm, u.rent, u.mgmt_fee,
    u.property_name, u.city, u.walk_min,  u.built_year, u.structure, u.store_id, u.store_name, u.last_cont_date, u.base_date,
    CASE WHEN uh.hold_id IS NOT NULL THEN LEAST(u.base_date, uh.hold_end) - GREATEST(u.last_cont_date, hold_start) + 1
	     ELSE 0 END AS hold_day,
	-- 最後の募集停止の期間
    MAX(hold_start) OVER (PARTITION BY u.unit_id) AS last_hold_start,
	MAX(hold_end) OVER (PARTITION BY u.unit_id) AS last_hold_end
  FROM not_cont_unit_base u
  LEFT JOIN practice.unit_holds uh ON u.unit_id = uh.unit_id AND uh.hold_end > u.last_cont_date AND u.base_date >= uh.hold_start
)
  SELECT
    property_id, unit_id, room_no, layout, area_sqm, rent, mgmt_fee,
    property_name, city, walk_min,  built_year, structure, store_id, store_name, last_cont_date, base_date,
	base_date - last_cont_date - SUM(hold_day) AS vacant_day
  FROM not_cont_unit_inhold
  -- 基準日内の場合、現在が募集停止のため、除外する
  WHERE NOT COALESCE(last_hold_start <= base_date AND base_date <= last_hold_end, FALSE)
  GROUP BY property_id, unit_id, room_no, layout, area_sqm, rent, mgmt_fee,
           property_name, city, walk_min,  built_year, structure, store_id, store_name, last_cont_date, base_date