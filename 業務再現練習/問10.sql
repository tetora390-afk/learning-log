DROP VIEW IF EXISTS practice.v_staff_grades;
CREATE VIEW practice.v_staff_grades AS
WITH staff_master AS (
  SELECT s.staff_id, s.staff_name, s.role, s.retire_date, sa.store_id, sa.from_date, sa.to_date
  FROM practice.staff s
  INNER JOIN practice.staff_assignments sa ON s.staff_id = sa.staff_id
), recent_3month_cnt AS (
  SELECT sm.staff_id, sm.staff_name, sm.store_id, sm.role, n.result,
         CASE WHEN sm.retire_date IS NULL THEN FALSE ELSE TRUE END AS is_retire,
		 sm.from_date, sm.to_date
  FROM practice.negotiations n
  LEFT JOIN staff_master sm ON n.staff_id = sm.staff_id AND n.negotiation_date >= sm.from_date AND COALESCE(n.negotiation_date <= sm.to_date, TRUE)
  -- 絞り込む間隔はここで調整する
  WHERE COALESCE(sm.to_date, '2026-12-20') - INTERVAL '3 month' <= n.negotiation_date
    AND COALESCE(sm.to_date, '2026-12-20') >= n.negotiation_date
), staff_cnt AS (
  SELECT -- 件数を出す
    staff_id, staff_name, store_id, role, from_date, to_date, is_retire,
	COUNT(*) AS cnt_nego,
	COUNT(*) FILTER (WHERE result = '成約') AS cnt_cont
  FROM recent_3month_cnt
  GROUP BY staff_id, staff_name, store_id, role, from_date, to_date, is_retire
)
SELECT
  staff_id, COALESCE(staff_name, '担当不明件数') AS staff_name, store_id, role, from_date, to_date, is_retire, cnt_nego, cnt_cont,
  COALESCE(ROUND(100.0 * NULLIF(cnt_cont, 0) / cnt_nego, 2), 0) AS per_contract
FROM staff_cnt c
 /* 注意
    ・移動前がある場合は別で集計して、移動する3か月前からのデータで集計している。また、退職済の場合も退職する3か月前からの集計をしている。
	　そのため基準日2026-12-20日からの直近3か月でのデータとは統計の時期が異なる
	・一人当たりの平均商談件数が14件、また直近3か月と短い期間であり、成約一件当たりの成約率への影響が大きくなる
 */