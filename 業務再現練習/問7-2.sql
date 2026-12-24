DROP VIEW IF EXISTS practice.v_contracts_not_CRM;
CREATE VIEW practice.v_contracts_not_CRM AS
SELECT
  c.contract_id, c.unit_id, c.tenant_id, c.contract_type, c.start_date, c.end_date,c. move_out_date, c.monthly_rent, c.mgmt_fee, 
  c.payment_method, c.guarantor_type, c.tenant_age_group, c.customer_id, c.property_id, c.room_no, c.layout, c.area_sqm, c.rent, 
  c.u_mgmt_fee, c.property_name, c.city, c.nearest_station, c.walk_min, c.built_year,c. structure, c.floors, c.owner_id, c.store_id, 
  c.store_name, c.regular_holiday, n.negotiation_id
FROM practice.v_contract_master c
LEFT JOIN practice.negotiations n ON c.unit_id = n.unit_id AND c.customer_id = n.customer_id AND n.result = '成約'
WHERE contract_type = '新規'
  AND n.negotiation_id IS NULL
  AND EXTRACT(YEAR FROM c.start_date) >= 2025