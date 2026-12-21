DROP VIEW IF EXISTS v_deal_tracking;
CREATE VIEW v_deal_tracking AS
WITH base AS (
  SELECT
    *,
    'CUS' || RIGHT('00000' || customer_no::TEXT, 6) AS customer_number,
	-- contract_id含めての全行重複のため、重複削除を行う
	ROW_NUMBER() OVER (PARTITION BY contract_id, unit_id, tenant_id, contract_type, start_date, end_date,
	                                move_out_date, monthly_rent, mgmt_fee, payment_method, guarantor_type,
									tenant_age_group, customer_no ORDER BY contract_id) AS dup_con
  FROM practice.contracts
), firsst_inq AS (
  SELECT
    inquiry_id, customer_id, inquiry_datetime::TIMESTAMP AS n_inquiry_datetime, media_code, inquiry_channel, property_id,
    ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY inquiry_datetime::TIMESTAMP) AS dup_inq
  FROM practice.inquiries
)
SELECT
b.customer_number,
i.n_inquiry_datetime,
m_mas.media_name,
s.staff_name,
b.start_date
FROM base b
INNER JOIN practice.customers cus ON b.customer_number = cus.customer_id
INNER JOIN firsst_inq i ON cus.customer_id = i.customer_id
LEFT JOIN practice.media_map m_map ON UPPER(i.media_code) = m_map.media_code
LEFT JOIN practice.media_master m_mas ON m_map.media_id = m_mas.media_id
LEFT JOIN practice.negotiations n ON i.customer_id = n.customer_id
LEFT JOIN practice.staff s ON n.staff_id = s.staff_id
WHERE i.dup_inq = 1
  AND n.result = '成約'
  AND b.dup_con = 1;