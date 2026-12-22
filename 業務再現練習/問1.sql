DROP VIEW IF EXISTS practice.v_contract_master;
CREATE VIEW practice.v_contract_master AS
WITH dup_cont AS (
  SELECT *,
         ROW_NUMBER() OVER (PARTITION BY contract_id, unit_id, tenant_id, contract_type, start_date, end_date, move_out_date, monthly_rent, mgmt_fee, payment_method, guarantor_type, tenant_age_group, customer_no
		                   ORDER BY contract_id) AS dup_num
  FROM practice.contracts
)
SELECT
  c.contract_id, c.unit_id, c.tenant_id, c.contract_type, c.start_date, c.end_date, c.move_out_date, c.monthly_rent, c.mgmt_fee, c.payment_method, c.guarantor_type, c.tenant_age_group, 
  'CUS' || RIGHT('00000' || c.customer_no::TEXT, 6) AS customer_id,
  u.property_id, u.room_no, NORMALIZE(u.layout, NFKC) AS layout, u.area_sqm, u.rent, u.mgmt_fee AS u_mgmt_fee,
  p.property_name, p.city, p.nearest_station, p.walk_min, p.built_year, p.structure, p.floors, p.owner_id, p.store_id,
  s.store_name, s.regular_holiday
FROM dup_cont c
INNER JOIN practice.units u ON c.unit_id = u.unit_id
INNER JOIN practice.properties p ON u.property_id = p.property_id
INNER JOIN practice.stores s ON p.store_id = s.store_id
WHERE c.dup_num = 1