DROP TABLE IF EXISTS tableau.unit_vacant_period;
CREATE TABLE tableau.unit_vacant_period AS
WITH unit_days AS ( -- 部屋と日数
  SELECT
    unit_id, property_id, room_no, layout, area_sqm, rent, mgmt_fee,
	GENERATE_SERIES(DATE '2025-01-01', DATE '2026-12-20', INTERVAL '1 day')::DATE AS days,
	DATE '2025-01-01' AS first_date,
    DATE '2026-12-20' AS last_date
  FROM practice.units
), is_vacant_unit AS (
  SELECT -- 部屋に契約を結合
    u.unit_id, u.property_id, u.room_no, u.layout, u.area_sqm, u.rent, u.mgmt_fee, u.days, u.first_date, u.last_date,
	CASE WHEN c.contract_id IS NOT NULL THEN 1 ELSE 0 END AS is_not_vacant_cnt
  FROM unit_days u
  LEFT JOIN practice.v_contract_master c ON u.unit_id = c.unit_id AND c.start_date <= u.days AND u.days <= COALESCE(c.move_out_date, c.end_date)
), is_hold_unit AS (
  SELECT -- 募集停止を結合
    u.unit_id, u.property_id, u.room_no, u.layout, u.area_sqm, u.rent, u.mgmt_fee, u.days, u.first_date, u.last_date, u.is_not_vacant_cnt,
	hold_id IS NULL AS is_not_hold
  FROM is_vacant_unit u
  LEFT JOIN practice.unit_holds uh ON u.unit_id = uh.unit_id AND uh.hold_start <= u.days AND uh.hold_end >= u.days

)
SELECT -- 市区と店舗を結合
  u.unit_id, u.property_id, p.property_name, u.room_no, u.layout, u.area_sqm, u.rent, u.mgmt_fee, u.days, u.first_date, u.last_date, u.is_not_vacant_cnt,
  p.city, s.store_id, s.store_name, is_not_hold
FROM is_hold_unit u
INNER JOIN practice.properties p ON u.property_id = p.property_id
INNER JOIN practice.stores s ON p.store_id = s.store_id