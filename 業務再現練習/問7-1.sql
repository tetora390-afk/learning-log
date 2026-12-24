DROP VIEW IF EXISTS practice.v_CRM_not_contracts;
CREATE VIEW practice.v_CRM_not_contracts AS
SELECT
  n.negotiation_id, n.inquiry_id, n.customer_id, n.negotiation_date, n.negotiation_type, n.staff_id, n.unit_id, n.result,
  c.contract_id
FROM practice.negotiations n
LEFT JOIN practice.v_contract_master c ON n.unit_id = c.unit_id AND n.customer_id = c.customer_id
WHERE n.result = '成約'
  AND c.unit_id IS NULL