SELECT COALESCE(t.nearest_station, s.station_master) AS 駅,
       t.件数,
	   s.line_name AS 路線
FROM (
  SELECT nearest_station, COUNT(*) AS 件数
  FROM nerima_clean
  GROUP BY nearest_station
) AS t
FULL JOIN station_master s ON t.nearest_station = s.station_name
WHERE t.件数 IS NULL
   OR s.line_name IS NULL;