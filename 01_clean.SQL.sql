CREATE TABLE kanagawa_clean AS
SELECT
  property_type,
  price_info_type,
  area_division,
  municipality_code,
  prefecture_name,
  municipality_name,
  district_name,
  NULLIF(REGEXP_REPLACE(NORMALIZE(nearest_station_name, NFKC), '\(.+\)$', ''),'') AS cln_nearest_station_name,
  SUBSTRING(nearest_station_name, '\((.+)\)') AS detail_nearest_station_name,
  CASE WHEN nearest_station_distance_min IS NULL THEN NULL
    WHEN nearest_station_distance_min = '30分～60分' THEN 30
    WHEN nearest_station_distance_min = '1H～1H30' THEN 60
    WHEN nearest_station_distance_min = '1H30～2H' THEN 90
    WHEN nearest_station_distance_min = '2H～' THEN 120
    ELSE nearest_station_distance_min::INTEGER END AS cln_nearest_station_distance_min,
  CASE WHEN nearest_station_distance_min IS NULL OR nearest_station_distance_min ~ '^[0-9]+$' THEN NULL
	ELSE nearest_station_distance_min END AS ambiguous_nearest_station_distance_min,
  trade_price_total::BIGINT AS cln_trade_price_total,
  tsubo_unit_price::INTEGER AS cln_tsubo_unit_price,
  NORMALIZE(floor_plan, NFKC) AS cln_floor_plan,
  NULLIF(REGEXP_REPLACE(area_sqm, '[^0-9]+', '', 'g'), '')::INTEGER AS cln_area_sqm,
  area_sqm LIKE '%以上' AS is_area_sqm_capped,
  trade_price_per_sqm::INTEGER AS cln_trade_price_per_sqm,
  land_shape,
  NULLIF(REGEXP_REPLACE(frontage, '[^0-9.]+', '', 'g'), '')::NUMERIC AS cln_frontage,
  frontage LIKE '%以上' AS is_frontage_capped,
  NULLIF(REGEXP_REPLACE(total_floor_area_sqm, '[^0-9]+', '', 'g'), '')::INTEGER AS cln_total_floor_area_sqm,
  total_floor_area_sqm LIKE '%未満' OR total_floor_area_sqm LIKE '%以上' AS is_total_floor_area_sqm_capped,
  SUBSTRING(building_year, '^[0-9]{4}')::INTEGER AS cln_building_year,
  building_year = '戦前' AS is_building_year_beforewar,
  NORMALIZE(building_structure, NFKC) AS cln_building_structure,
  land_use,
  intended_use,
  front_road_direction,
  front_road_type,
  front_road_width_m::NUMERIC AS cln_front_road_width_m,
  NORMALIZE(urban_planning, NFKC) AS cln_urban_planning,
  building_coverage_ratio_pct::INTEGER AS cln_building_coverage_ratio_pct,
  floor_area_ratio_pct::INTEGER AS cln_floor_area_ratio_pct,
  MAKE_DATE(SUBSTRING(trade_period, '^[0-9]{4}')::INTEGER,
           (SUBSTRING(trade_period, '年第(\d)四半期')::INTEGER - 1) * 3 + 1, 1) AS cln_trade_period,
  renovation,
  transaction_circumstances,
  2 <= ROW_NUMBER() OVER (PARTITION BY property_type,price_info_type,area_division,municipality_code,prefecture_name,municipality_name,
                                       district_name,nearest_station_name,nearest_station_distance_min,trade_price_total,tsubo_unit_price,
                                       floor_plan,area_sqm,trade_price_per_sqm,land_shape,frontage,total_floor_area_sqm,building_year,
                                       building_structure,land_use,intended_use,front_road_direction,front_road_type,front_road_width_m,
                                       urban_planning,building_coverage_ratio_pct,floor_area_ratio_pct,trade_period,renovation,
                                       transaction_circumstances) AS is_duplicate,
  all_id
FROM public.kanagawa_raw;