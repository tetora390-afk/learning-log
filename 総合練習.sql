SELECT
  year || 'Q' || quarter AS 四半期,
  COUNT(*) AS 全件,
  ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY unit_price) / 10000)::NUMERIC, 1) AS median_man_per_m2,
  COUNT(*) FILTER (WHERE price_type = '成約価格情報') AS 成約価格件数,
  ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY unit_price) FILTER (WHERE price_type = '成約価格情報') / 10000)::NUMERIC, 1) AS 件数,
  COUNT(*) FILTER (WHERE price_type = '不動産取引価格情報') AS 不動産取引価格件数,
  ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY unit_price) FILTER (WHERE price_type = '不動産取引価格情報') / 10000)::NUMERIC, 1) AS 件数
FROM trades
WHERE KIND = '中古マンション等'
  AND year IS NOT NULL
  AND is_23ku
GROUP BY year, quarter
ORDER BY year, quarter;--情報の偏りによるデータのずれに気を付ける




WITH base AS (
  SELECT
    city, station,
	COUNT(*) AS cnt,
	PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY unit_price) AS med
  FROM trades
  WHERE kind = '中古マンション等'
    AND is_23ku
	AND year BETWEEN 2024 AND 2025
	AND unit_price IS NOT NULL
  GROUP BY city, station
  HAVING COUNT(*) >= 30
),
fil AS(
  SELECT
    *,
	ROW_NUMBER() OVER (PARTITION BY city ORDER BY med DESC) AS med_num
  FROM base
)
SELECT
  city, station, cnt,
  ROUND((med / 10000)::NUMERIC, 1) AS median_man_per_m2
FROM fil
WHERE med_num = 1
ORDER BY median_man_per_m2 DESC; --グループ化＋最も高い等の順位の場合は素直にWITH句