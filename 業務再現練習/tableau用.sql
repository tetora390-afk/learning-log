WITH dup_inq As (
  SELECT inquiry_id, customer_id, 
         TO_DATE(inquiry_datetime, 'YYYY/MM/DD') AS inquiry_date,
         UPPER(media_code) AS media_code, 
		 inquiry_channel, property_id,
         ROW_NUMBER() OVER (PARTITION BY inquiry_id, customer_id, inquiry_datetime, media_code, inquiry_channel, property_id) AS dup_num
  FROM practice.inquiries
), properties_base AS (
  SELECT property_id, property_name, city, nearest_station, walk_min,
         built_year, structure, floors, owner_id, p.store_id, store_name, regular_holiday
  FROM practice.properties p
  INNER JOIN practice.stores s ON p.store_id = s.store_id
), clean_inq AS (
  SELECT -- 店舗・市区・月の反響表
    i.inquiry_id, i.customer_id,
	COALESCE(p.store_name, '店舗不明')AS store_name,
	COALESCE(p.city, '市区不明') AS city,
    DATE_TRUNC('month', i.inquiry_date)::DATE AS inquiry_month,
    i.inquiry_channel, i.property_id
  FROM dup_inq i
  LEFT JOIN properties_base p ON i.property_id = p.property_id
  WHERE i.dup_num = 1
), clean_nego AS (
  SELECT -- 店舗・市区・月の成約表
    n.inquiry_id, n.customer_id, 
	COALESCE(p.store_name, '店舗不明')AS store_name,
	COALESCE(p.city, '市区不明') AS city,
	DATE_TRUNC('month', n.negotiation_date)::DATE AS negotiation_month,
	n.unit_id
  FROM practice.negotiations n
  INNER JOIN practice.units u ON n.unit_id = u.unit_id
  INNER JOIN properties_base p ON u.property_id = p.property_id
  WHERE n.result = '成約'
), unit_base AS (
  SELECT
    p.property_id, p.city, p.store_name, u.unit_id,
	GENERATE_SERIES( DATE '2025-01-01', DATE '2026-12-20', INTERVAL '1 month')::DATE AS months
  FROM practice.units u
  INNER JOIN properties_base p ON u.property_id = p.property_id
), unit_month_iscont AS (
  SELECT -- 部屋ごとの契約判定(数値)
    u.property_id, u.city, u.store_name, u.unit_id, u.months,
	CASE WHEN c.unit_id IS NOT NULL THEN 1 ELSE 0 END AS now_cont_0or1,
	CASE WHEN h.hold_id IS NULL THEN FALSE ELSE TRUE END AS is_hold
  FROM unit_base u
  LEFT JOIN practice.v_contract_master c ON u.unit_id = c.unit_id AND c.start_date <= u.months AND u.months <= COALESCE(c.move_out_date, c.end_date)
  LEFT JOIN practice.unit_holds h ON u.unit_id = h.unit_id AND h.hold_start <= u.months AND u.months <= h.hold_end
)
  SELECT -- 滞納率表
    c.property_id, p.city, p.store_name, c.unit_id, 
    TO_DATE(r.due_month, 'YYYY-MM') AS months, r.billed_amount, 
    r.due_date, r.paid_date,
    COALESCE(r.paid_amount, 0),
    r.billed_amount - COALESCE(r.paid_amount, 0) AS unpaid_amount,
    COALESCE(TO_DATE(r.due_month, 'YYYY-MM') + INTERVAL '30 day' < r.paid_date, TRUE)
    OR r.billed_amount - COALESCE(r.paid_amount, 0) > 0 AS non_payment
  FROM practice.rent_payments r
  INNER JOIN practice.v_contract_master c ON r.contract_id = c.contract_id
  INNER JOIN properties_base p ON c.property_id = p.property_id
  WHERE r.paid_amount IS NOT NULL AND r.billed_amount > r.paid_amount
