CREATE OR REPLACE VIEW public.v_station_buildingyear_distance AS
WITH date_and_age AS (
  SELECT *,
        (EXTRACT(YEAR FROM cln_trade_period) - cln_building_year)::INTEGER AS building_age,
		COALESCE(EXTRACT(YEAR FROM cln_trade_period) - cln_building_year < 0, FALSE) AS is_future
  FROM public.kanagawa_clean
)
SELECT 
cln_nearest_station_name, building_age, is_building_year_beforewar, cln_nearest_station_distance_min,
COUNT(*) AS cnt,
ROUND(AVG(cln_trade_price_total) / 10000) AS avg_man_price,
ROUND((PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY cln_trade_price_total) / 10000))::INTEGER AS q1_man_price,
ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY cln_trade_price_total) / 10000))::INTEGER AS num_man_price,
ROUND((PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY cln_trade_price_total) / 10000))::INTEGER AS q3_man_price,
MAX(cln_trade_price_total) / 10000 AS max_man_price, MIN(cln_trade_price_total) / 10000 AS min_man_price
FROM date_and_age
WHERE (property_type = '宅地(土地と建物)' OR property_type = '中古マンション等')
  AND NOT is_future
  AND NOT COALESCE(is_duplicate, FALSE)
GROUP BY cln_nearest_station_name, building_age, is_building_year_beforewar, cln_nearest_station_distance_min
HAVING COUNT(*) >= 3
ORDER BY cln_nearest_station_name, building_age, COALESCE(is_building_year_beforewar, FALSE) DESC, cln_nearest_station_distance_min;