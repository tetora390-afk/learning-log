DROP TABLE IF EXISTS tableau.store_neg;
CREATE TABLE tableau.store_neg AS
WITH dup_inq As ( -- 重複削除反響
  SELECT inquiry_id, customer_id, 
         TO_DATE(inquiry_datetime, 'YYYY/MM/DD') AS inquiry_date,
         UPPER(media_code) AS media_code, 
		 inquiry_channel, property_id,
         ROW_NUMBER() OVER (PARTITION BY inquiry_id, customer_id, inquiry_datetime, media_code, inquiry_channel, property_id) AS dup_num
  FROM practice.inquiries
), properties_base AS ( -- 物件＆店舗
  SELECT property_id, property_name, city, nearest_station, walk_min,
         built_year, structure, floors, owner_id, p.store_id, store_name, regular_holiday
  FROM practice.properties p
  INNER JOIN practice.stores s ON p.store_id = s.store_id
), clean_inq AS (
  SELECT -- 反響表
    i.inquiry_id, i.customer_id, p.store_id, p.store_name, p.city, i.inquiry_date, i.inquiry_channel, i.property_id
  FROM dup_inq i
  LEFT JOIN properties_base p ON i.property_id = p.property_id
  WHERE i.dup_num = 1
), clean_neg AS (
  SELECT -- 商談表
    n.negotiation_id, n.inquiry_id, n.customer_id, p.property_id, n.unit_id, n.result, 
	n.staff_id, s.staff_name, s.role, n.negotiation_date, p.store_name, p.city
  FROM practice.negotiations n
  INNER JOIN practice.units u ON n.unit_id = u.unit_id
  LEFT JOIN properties_base p ON u.property_id = p.property_id
  LEFT JOIN practice.staff s ON n.staff_id = s.staff_id
)
  SELECT -- 反響ー商談表
    i.inquiry_id, i.customer_id, i.inquiry_channel, i.property_id, n.unit_id, i.inquiry_date,
	COALESCE(n.city, i.city) AS city,
	COALESCE(n.store_name, i.store_name, '店舗不明')AS store_name,
	n.staff_id, COALESCE(n.staff_name, '担当不明') AS staff_name, n.role,
	n.negotiation_id, n.negotiation_date,
	n.result
  FROM clean_inq i
  INNER JOIN clean_neg n ON i.inquiry_id = n.inquiry_id
 /* 注意
    基本は商談で扱った物件の店舗・市区で、ない場合は反響での物件の店舗・市区として扱う
	反響率の計算はこちらで行うように
 */