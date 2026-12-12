UPDATE trades_work
SET station_name = REGEXP_REPLACE(station, '\(.*\)$', ''),
    station_note = SUBSTRING(station FROM '\(.*\)$');