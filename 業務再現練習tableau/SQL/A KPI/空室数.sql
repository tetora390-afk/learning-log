DROP TABLE IF EXISTS tableau.unit_vacant_period;
CREATE TABLE tableau.unit_vacant_period AS
WITH unit_days AS ( -- 部屋と日数
  SELECT
    unit_id, property_id, room_no, layout, area_sqm, rent, mgmt_fee,
	DATE '2025-01-01' AS first_date,
    DATE '2026-12-20' AS last_date
  FROM practice.units
), holds_unit_days AS (
  SELECT -- 募集停止期間の考慮
    u.unit_id, u.property_id, u.room_no, u.layout, u.area_sqm, u.rent, u.mgmt_fee, u.first_date, u.last_date,
	last_date - first_date + 1 AS all_days_not_hold,
	CASE WHEN hold_id IS NOT NULL THEN LEAST(uh.hold_end, u.last_date) - GREATEST(uh.hold_start, u.first_date) + 1 ELSE 0 END AS hold_days
  FROM unit_days u
  LEFT JOIN practice.unit_holds uh ON u.unit_id = uh.unit_id AND uh.hold_end >= u.first_date AND uh.hold_start <= u.last_date
), unit_all_days AS (
  SELECT -- 複数回の募集停止を部屋ごとにまとめる
    unit_id, property_id, room_no, layout, area_sqm, rent, mgmt_fee, first_date, last_date,
    all_days_not_hold - SUM(hold_days) AS all_days
  FROM holds_unit_days
  GROUP BY unit_id, property_id, room_no, layout, area_sqm, rent, mgmt_fee, first_date, last_date, all_days_not_hold
), holds_cont_days AS (
  SELECT -- 契約ごとの募集停止期間の考慮
    c.contract_id, c.unit_id, c.start_date, COALESCE(c.move_out_date, c.end_date) AS end_date,
	CASE WHEN uh.hold_id IS NOT NULL THEN LEAST(uh.hold_end, COALESCE(c.move_out_date, c.end_date)) - GREATEST(uh.hold_start, start_date) + 1 ELSE 0 END AS hold_days
  FROM practice.v_contract_master c
  LEFT JOIN practice.unit_holds uh ON c.unit_id = uh.unit_id AND uh.hold_end >= c.start_date AND uh.hold_start <= COALESCE(c.move_out_date, c.end_date)
), cont_days AS (
  SELECT -- 複数回の募集停止を部屋ごとにまとめる
    contract_id, unit_id, start_date, end_date, SUM(hold_days)
  FROM holds_cont_days
  GROUP BY contract_id, unit_id, start_date, end_date
), unit_cont_dup AS (
  SELECT -- 部屋に契約を結合
    u.unit_id, u.property_id, u.room_no, u.layout, u.area_sqm, u.rent, u.mgmt_fee, u.first_date, u.last_date, u.all_days,
	CASE WHEN c.contract_id IS NOT NULL THEN LEAST(c.end_date, u.last_date) - GREATEST(c.start_date, u.first_date) + 1 ELSE 0 END AS cont_period
  FROM unit_all_days u
  LEFT JOIN cont_days c ON u.unit_id = c.unit_id AND u.first_date <= c.end_date AND c.start_date <= u.last_date
)
  SELECT -- 部屋ごとにまとめて空室日数を割り出す
    unit_id, property_id, room_no, layout, area_sqm, rent, mgmt_fee, all_days,
	all_days - SUM(cont_period) AS vacant_period
  FROM unit_cont_dup
  GROUP BY unit_id, property_id, room_no, layout, area_sqm, rent, mgmt_fee, all_days