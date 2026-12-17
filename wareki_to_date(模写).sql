CREATE OR REPLACE FUNCTION wareki_to_date(s TEXT) RETURNS DATE LANGUAGE sql STABLE AS $$
  WITH era_range AS (
    SELECT era, abbr, offset_year, start_date,
	       LEAD(start_date) OVER (ORDER BY start_date) AS end_excl
	FROM public.era_master
  ), p AS (
    SELECT COALESCE(
      REGEXP_MATCH(s, '^(大正|昭和|平成|令和)(元|\d+)年(\d{1,2})月(\d{1,2})日$'),
	  REGEXP_MATCH(s, '^([TSHR])(元|\d+)\.(\d{1,2})\.(\d{1,2})$')) AS m
  ), c AS (
    SELECT (CASE WHEN m[2] = '元' THEN 1 ELSE m[2]::INTEGER END + r.offset_year) || '-' || m[3]::INTEGER || '-' || m[4]::INTEGER AS txt,
	       r.start_date, r.end_excl
	FROM p JOIN era_range r ON r.era = p.m[1] OR r.abbr = p.m[1]
  ), d AS (
    SELECT CASE WHEN pg_input_is_valid(txt, 'DATE') THEN txt::DATE END AS dt, start_date, end_excl FROM c
  )
  SELECT dt FROM d WHERE dt >= start_date AND (end_excl IS NULL OR dt < end_excl)
$$;