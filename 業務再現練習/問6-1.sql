DROP VIEW IF EXISTS practice.contract_billing_table;
CREATE VIEW practice.contract_billing_table AS
WITH dup_payments AS ( -- 全行重複は二重請求になりかねないため削除
  SELECT *, ROW_NUMBER() OVER (PARTITION BY payment_id, contract_id, due_month, due_date, billed_amount, paid_amount, paid_date) AS dup_num
  FROM practice.rent_payments
), rp_base AS ( -- 契約・月ごとの金額表
  SELECT 
    contract_id,
    (due_month || '-01')::DATE AS due_month_top,
	due_date,
    MAX(billed_amount) AS billed_amount,
    SUM(paid_amount) AS all_paid_amount,
    SUM(paid_amount) FILTER (WHERE COALESCE(paid_date, '2026-12-20'::DATE) - due_date <= 30) AS ahead_paid_amount 
	-- 未払いの場合の日付はCURRENT_DATEなどでもいい
  FROM dup_payments
  WHERE dup_num = 1
  GROUP BY contract_id, (due_month || '-01')::DATE, due_date
), paid AS ( -- 滞納額等計算
  SELECT
    contract_id,
	due_month_top,
	due_date,
	billed_amount,
	all_paid_amount,
	billed_amount - COALESCE(ahead_paid_amount, 0) AS non_payment,
	billed_amount - COALESCE(all_paid_amount, 0) AS arrears
  FROM rp_base
) -- 契約ごとの表
SELECT
  c.contract_id,
  SUM(p.billed_amount) AS billed_amount,
  SUM(all_paid_amount) AS all_paid_amount,
  SUM(p.non_payment) AS non_payment,
  SUM(p.arrears) AS arrears
FROM practice.v_contract_master c
INNER JOIN paid p ON c.contract_id = p.contract_id
GROUP BY c.contract_id
  /* 注意
     ：滞納する(遅れて出す)データと、未納な(支払っていない)データを同時に把握できる表のほうが催促の順番等の指標になりやすいと考えたため、別で示した。
     ：2026年12月分は、まだ払っていない状態でも30日が経過していないため、
	 　請求額はそのまま、入金額はすでに払った分として扱えるが、滞納額・未納額は基準日時点で支払われていないものも含む。
	   (請求額・入金額をそろえてかつ、まだ支払われていないところがどこかの把握のために滞納額・未納額を早めに明示した)
  */