DROP VIEW IF EXISTS practice.method_billing_table;
CREATE VIEW practice.method_billing_table AS
WITH dup_payments AS ( -- 全行重複は二重請求になりかねないため削除
  SELECT *, ROW_NUMBER() OVER (PARTITION BY payment_id, contract_id, due_month, due_date, billed_amount, paid_amount, paid_date) AS dup_num
  FROM practice.rent_payments
), rp_base AS ( -- 契約・月ごとの金額表
  SELECT 
    contract_id,
    (due_month || '-01')::DATE AS due_month_top,
    MAX(billed_amount) AS billed_amount,
    SUM(paid_amount) AS all_paid_amount,
    SUM(paid_amount) FILTER (WHERE COALESCE(paid_date, '2026-12-20'::DATE) - due_date <= 30) AS ahead_paid_amount -- 未払いの場合の日付はCURRENT_DATEなどでもいい
  FROM dup_payments
  WHERE dup_num = 1
  GROUP BY contract_id, (due_month || '-01')::DATE, due_date
), paid AS ( -- 滞納額等計算
  SELECT
    contract_id,
	due_month_top,
	billed_amount,
	billed_amount - COALESCE(ahead_paid_amount, 0) AS non_payment,
	billed_amount - COALESCE(all_paid_amount, 0) AS arrears
  FROM rp_base
), m AS ( -- 支払方法表
  SELECT DISTINCT payment_method FROM practice.v_contract_master
), cos_table AS ( -- 契約ごとの表
  SELECT
    c.payment_method,
    due_month_top,
    p.billed_amount,
    p.non_payment,
    p.arrears
  FROM practice.v_contract_master c
  INNER JOIN paid p ON c.contract_id = p.contract_id
)
SELECT
  c.due_month_top,
  m.payment_method,
  ROUND(100.0 * SUM(c.non_payment) / NULLIF(SUM(c.billed_amount), 0), 2) AS non_payment_probability,
  ROUND(100.0 * SUM(c.arrears) / NULLIF(SUM(c.non_payment), 0), 2) AS arrears_probability
FROM m
LEFT JOIN cos_table c ON m.payment_method = c.payment_method
GROUP BY c.due_month_top, m.payment_method
-- 6-1でも示したが、滞納と未納を分けて、滞納額における未納率も割り出した。また、12月の扱いも注意
-- 滞納率が0.00％(滞納なし)の場合は未納の割合はNULLにして、滞納はあるが未納はなしの0.00と区別した