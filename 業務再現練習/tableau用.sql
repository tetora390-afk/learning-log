CREATE TABLE mont_recent_vacancies AS
WITH dup_inq As ( -- 重複削除反響
  SELECT inquiry_id, customer_id, 
         TO_DATE(inquiry_datetime, 'YYYY/MM/DD') AS inquiry_date,
         UPPER(media_code) AS media_code, 
		 inquiry_channel, property_id,
         ROW_NUMBER() OVER (PARTITION BY inquiry_id, customer_id, inquiry_datetime, media_code, inquiry_channel, property_id) AS dup_num
  FROM practice.inquiries
), properties_base AS ( -- 商談＆店舗
  SELECT property_id, property_name, city, nearest_station, walk_min,
         built_year, structure, floors, owner_id, p.store_id, store_name, regular_holiday
  FROM practice.properties p
  INNER JOIN practice.stores s ON p.store_id = s.store_id
), unit_base_month AS ( -- 部屋＆月
  SELECT
    p.property_id, p.city, p.store_name, u.unit_id,
	GENERATE_SERIES( DATE '2025-01-01', DATE '2026-12-20', INTERVAL '1 month')::DATE AS months
  FROM practice.units u
  INNER JOIN properties_base p ON u.property_id = p.property_id
), unit_base_day AS ( -- 部屋＆日
  SELECT
    p.property_id, p.city, p.store_name, u.unit_id,
	GENERATE_SERIES( DATE '2025-01-01', DATE '2026-12-20', INTERVAL '1 day')::DATE AS days
  FROM practice.units u
  INNER JOIN properties_base p ON u.property_id = p.property_id
), clean_inq AS (
  SELECT -- 反響表
    i.inquiry_id, i.customer_id,
	COALESCE(p.store_name, '店舗不明')AS store_name,
	COALESCE(p.city, '市区不明') AS city,
    DATE_TRUNC('month', i.inquiry_date)::DATE AS inquiry_month,
     COALESCE(m.media_name, '媒体不明') AS media_name, 
	i.inquiry_channel, i.property_id
  FROM dup_inq i
  LEFT JOIN properties_base p ON i.property_id = p.property_id
  LEFT JOIN practice.media_map mm ON i.media_code = mm.media_code
  LEFT JOIN practice.media_master m ON mm.media_id = m.media_id
  WHERE i.dup_num = 1
), clean_nego AS (
  SELECT -- 商談表
    n.negotiation_id, n.inquiry_id, n.customer_id, 
	COALESCE(p.store_name, '店舗不明')AS store_name,
	COALESCE(p.city, '市区不明') AS city,
	n.negotiation_date, n.negotiation_type,
	n.unit_id, COALESCE(s.staff_name, '担当不明') AS staff_name, s.role, n.result,
	'2026-12-20'::DATE - n.negotiation_date AS day_ago,
	CASE WHEN n.result = '検討中' AND LEAD(n.negotiation_id) OVER (PARTITION BY n.customer_id ORDER BY n.negotiation_date) IS NULL THEN TRUE
	     ELSE FALSE END AS continued
  FROM practice.negotiations n
  INNER JOIN practice.units u ON n.unit_id = u.unit_id
  INNER JOIN properties_base p ON u.property_id = p.property_id
  LEFT JOIN practice.staff s ON n.staff_id = s.staff_id
), unit_month_iscont AS (
  SELECT -- 部屋ごとの契約判定(数値)
    u.property_id, u.city, u.store_name, u.unit_id, u.months,
	CASE WHEN c.unit_id IS NULL THEN 1 ELSE 0 END AS now_cont_0or1,
	h.hold_id IS NOT NULL AS is_hold
  FROM unit_base_month u
  LEFT JOIN practice.v_contract_master c ON u.unit_id = c.unit_id AND c.start_date <= u.months AND u.months <= COALESCE(c.move_out_date, c.end_date)
  LEFT JOIN practice.unit_holds h ON u.unit_id = h.unit_id AND h.hold_start <= u.months AND u.months <= h.hold_end
), last_cont_dup AS (
  SELECT -- 最後からの契約日ランク
    property_id, unit_id, room_no, layout, area_sqm, rent, mgmt_fee, 
	COALESCE(move_out_date, end_date) AS end_date,
    RANK() OVER (PARTITION BY unit_id ORDER BY COALESCE(move_out_date, end_date) DESC) AS last_cont_rnk
  FROM practice.v_contract_master
), last_cont AS ( -- 空室日数と募集停止期間
  SELECT u.property_id, u.unit_id, u.room_no, u.layout, u.area_sqm, u.rent, u.mgmt_fee, 
         COALESCE(c.end_date, DATE '2025-01-01') AS end_date,
         DATE '2026-12-20' - COALESCE(c.end_date, DATE '2025-01-01') AS vacant_day_not_hold,
		 CASE WHEN uh.hold_end >= DATE '2026-12-20' THEN DATE '2026-12-20' - GREATEST(uh.hold_start, COALESCE(c.end_date, DATE '2025-01-01') + 1) + 1
		      WHEN uh.hold_end < DATE '2026-12-20' THEN uh.hold_end -  GREATEST(uh.hold_start, COALESCE(c.end_date, DATE '2025-01-01') + 1)
			  ELSE 0 END AS exclusion_days_dup
  FROM practice.units u
  LEFT JOIN last_cont_dup c ON u.unit_id = c.unit_id AND c.last_cont_rnk = 1
  LEFT JOIN practice.unit_holds uh ON u.unit_id = uh.unit_id AND COALESCE(c.end_date, DATE '2025-01-01') < uh.hold_end AND DATE '2026-12-20' >= uh.hold_start
  WHERE c.unit_id IS NULL
     OR c.end_date <= '2026-12-20'
), mont_recent_vacancies AS ( -- 現在契約なしの部屋の日数
  SELECT property_id, unit_id, room_no, layout, area_sqm, rent, mgmt_fee, end_date,
         vacant_day_not_hold - SUM(exclusion_days_dup) AS vacant_day
  FROM last_cont
  GROUP BY property_id, unit_id, room_no, layout, area_sqm, rent, mgmt_fee, end_date, vacant_day_not_hold
), dup_rent_payments AS (
  SELECT *,
         ROW_NUMBER () OVER (PARTITION BY payment_id, contract_id, due_month, due_date, billed_amount, paid_amount, paid_date) AS dup_num
  FROM practice.rent_payments
), non_payments AS (
  SELECT -- 滞納率表
    c.property_id, p.city, p.store_name, c.unit_id, 
    TO_DATE(r.due_month, 'YYYY-MM') AS months,
    r.due_date, r.paid_date, r.billed_amount, 
    COALESCE(r.paid_amount, 0) AS paid_amount,
    r.billed_amount - COALESCE(r.paid_amount, 0) AS unpaid_amount,
    COALESCE(TO_DATE(r.due_month, 'YYYY-MM') + INTERVAL '30 day' < r.paid_date, TRUE) AS non_payment
  FROM dup_rent_payments r
  INNER JOIN practice.v_contract_master c ON r.contract_id = c.contract_id
  INNER JOIN properties_base p ON c.property_id = p.property_id
  WHERE dup_num = 1
), ad_costs AS (
  SELECT
    m.media_id, m.media_name, m.media_type, m.billing_type,
	COALESCE(DATE_TRUNC('month', TO_DATE(d.date, 'YYYYMMDD'))::DATE, TO_DATE(p.month, 'YYYY/MM')) AS months,
	COALESCE(d.cost, p.fee) AS costs
  FROM practice.media_master m
  LEFT JOIN practice.ad_daily d ON m.media_id = d.media_id
  LEFT JOIN practice.portal_monthly p ON m.media_id = p.media_id
), media_month_cost AS (
  SELECT -- 月ごとの広告費
    media_id, media_name, media_type, billing_type, months,
	COALESCE(SUM(costs), 0) AS month_cost
  FROM ad_costs
  GROUP BY media_id, media_name, media_type, billing_type, months
  ORDER BY media_id, months
), media_days AS (
  SELECT
    GENERATE_SERIES(DATE '2025-01-01', DATE '2026-12-20', INTERVAL '1 day')::DATE AS days,
	m.media_name, m.media_id
  FROM practice.media_master m
)
  SELECT
    m.media_name, days,
	COALESCE(ad.clicks, pm.page_views::NUMERIC / (MAX(days) OVER (PARTITION BY DATE_TRUNC('month', days)::DATE) + 1
	                                                   - DATE_TRUNC('month', days)::DATE)) AS view_days,
	COALESCE(ad.cost, pm.fee::NUMERIC / ((DATE_TRUNC('month', days) + INTERVAL '1 month')::DATE - DATE_TRUNC('month', days)::DATE)) AS cont_days
  FROM media_days m
  LEFT JOIN practice.ad_daily ad ON m.media_id = ad.media_id AND m.days = ad.date::DATE
  LEFT JOIN practice.portal_monthly pm ON m.media_id = pm.media_id AND DATE_TRUNC('month', days)::DATE = TO_DATE(month, 'YYYY-MM')::DATE