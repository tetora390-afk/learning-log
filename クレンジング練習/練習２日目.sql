UPDATE trades_work
SET walk_min = SUBSTRING(walk_raw FROM '^[0-9]+$')::INTEGER,
    walk_over30 = (SELECT CASE WHEN walk_raw IS NULL THEN NULL
	                           WHEN walk_raw !~ '^[0-9]+$' THEN TRUE ELSE FALSE END),
	area_m2 = NULLIF(REGEXP_REPLACE(area_raw, '[^0-9]', '', 'g'), '')::NUMERIC,
	area_capped = (area_raw LIKE '%以上'),
	floor_area_m2 = NULLIF(REGEXP_REPLACE(floor_area_raw, '[^0-9]', '', 'g'), '')::NUMERIC,
	floor_area_capped = CASE WHEN floor_area_raw ~ '.+以上$' THEN TRUE ELSE FALSE END,
	frontage_m = NULLIF(REGEXP_REPLACE(frontage, '[^0-9]', '', 'g'), '')::NUMERIC,
	frontage_capped = CASE WHEN frontage ~ '.+以上$' THEN TRUE ELSE FALSE END,
	price_yen = price::BIGINT;
	--無理に一つの列に情報を入れるのではなくBOOLEANで別の列も合わせるといい