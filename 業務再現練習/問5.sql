DROP VIEW IF EXISTS practice.v_unit_table;
CREATE VIEW practice.v_unit_table AS
WITH p AS (
  SELECT GENERATE_SERIES('2025-01-01'::DATE, '2026-12-20'::DATE, '1 DAY'::INTERVAL )::DATE AS periods
), all_u AS ( -- 全部屋数
  SELECT COUNT(*) AS all_unit
  FROM practice.units
), num_h AS (  -- 日ごとの募集停止数
  SELECT
    p.periods, COUNT(*) AS num_holds
  FROM p
  INNER JOIN practice.unit_holds uh ON p.periods >= uh.hold_start AND p.periods <= uh.hold_end
  LEFT JOIN practice.v_contract_master c ON uh.unit_id = c.unit_id 
         AND p.periods >= start_date AND p.periods <= COALESCE(move_out_date, end_date)
  WHERE c.unit_id IS NULL
  GROUP BY p.periods
  -- 募集停止件数0の日は20件ある
), num_all_unit AS ( -- 総室数
  SELECT
    p.periods, a.all_unit - COALESCE(nh.num_holds, 0) AS num_all
  FROM p
  CROSS JOIN all_u a
  LEFT JOIN num_h nh on p.periods = nh.periods
), num_c AS (  -- 契約中部屋数
  SELECT p.periods, COUNT(*) AS num_con
  FROM p
  -- 早期退去を優先
  INNER JOIN practice.v_contract_master c ON p.periods >= start_date AND p.periods <= COALESCE(c.move_out_date, c.end_date)
  GROUP BY p.periods
)
SELECT
  a.periods,
  a.num_all - c.num_con AS num_vacant,
  a.num_all AS num_all_unit,
  ROUND(100.0 * (a.num_all - c.num_con) / a.num_all, 2) AS rate_vacant
FROM num_all_unit a
INNER JOIN num_c c ON a.periods = c.periods;