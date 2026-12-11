WITH base AS (
  SELECT
    CASE
      WHEN walk_min <= 5 THEN '1:5分以内'
	  WHEN walk_min <= 10 THEN '2:6~10分'
	  WHEN walk_min <= 15 THEN '3:11~15分'
	  ELSE '4:16分以上'
    END AS 駅距離,
    COUNT(*) AS 件数,
    ROUND(AVG(price)) AS 平均総額,
    ROUND(AVG(area)) AS 平均面積,
    ROUND(AVG(unit_price)) AS 平均平米単価
  FROM trades
  WHERE kind = '中古マンション等'
    AND area IS NOT NULL
  GROUP BY 駅距離
)
SELECT *, ROUND(100.0 * 平均平米単価 / FIRST_VALUE(平均平米単価) OVER(ORDER BY 駅距離), 1) AS 駅近に対する割合
FROM base
ORDER BY 駅距離;--駅近に対する駅距離ごとの割合

