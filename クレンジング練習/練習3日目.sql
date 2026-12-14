UPDATE trades_work AS t
SET is_dup = s.unique >= 2
FROM (
  SELECT raw_id,
         ROW_NUMBER() OVER(PARTITION BY kind,price_type,region,
		   city_code,pref,city,district,station,walk_raw,price,tsubo_price,
		   layout,area_raw,unit_price_raw,land_shape,frontage,floor_area_raw,
		   built_raw,structure,usage,purpose,road_dir,road_type,road_width,city_plan,
		   coverage_ratio,far_ratio,period,renovation,remarks ORDER BY raw_id) AS unique
  FROM trades_work ) AS s 
  WHERE t.raw_id = s.raw_id;
  --FALSEで上書きするよりWHEREで条件の時だけTRUEにする場合(答えのほう)が早い



  UPDATE trades_work AS s
SET is_outlier = TRUE
FROM (
  SELECT
    kind,
    PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY unit_price_m2) AS q1,
	PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY unit_price_m2) AS q3
  FROM trades_work
  WHERE NOT is_dup
    AND unit_price_m2 IS NOT NULL
  GROUP BY kind
) AS t
WHERE s.kind = t.kind
  AND (s.unit_price_m2 > t.q3 + (t.q3 - t.q1) * 1.5 OR
       s.unit_price_m2 < t.q1 - (t.q3 - t.q1) * 1.5)
  AND NOT is_dup;


WITH b AS (
  SELECT
    raw_id, kind, unit_price_m2
  FROM trades_work
  WHERE unit_price_m2 IS NOT NULL
    AND NOT is_dup
),
q AS (
  SELECT
    kind,
	PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY unit_price_m2) AS q1,
    PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY unit_price_m2) AS q3
  FROM b
  GROUP BY kind
),
f AS (
  SELECT
  b.raw_id FROM b
  INNER JOIN q ON b.kind = q.kind
  WHERE b.unit_price_m2 > q.q3 + (q.q3 - q.q1) * 1.5
     OR b.unit_price_m2 < q.q1 - (q.q3 - q.q1) * 1.5 PRIMARY
)
UPDATE trades_work
SET is_outlier = TRUE WHERE raw_id IN (SELECT raw_id FROM f);
--上自分、下答え、PRIMARYKEY 等で絞った後にWHERE ... IN ()で絞れる