component output="false" {
	private query function sql(required string statement, struct params={}) {
		return queryExecute(arguments.statement, arguments.params, {datasource: "irrigation"});
	}

	private struct function parameter(required any value) {
		return {value: arguments.value, cfsqltype: "cf_sql_varchar"};
	}

	private array function timezones() {
		return [
			{"value": "EST5EDT,M3.2.0,M11.1.0", "label": "Eastern (daylight saving)"},
			{"value": "CST6CDT,M3.2.0,M11.1.0", "label": "Central (daylight saving)"},
			{"value": "MST7MDT,M3.2.0,M11.1.0", "label": "Mountain (daylight saving)"},
			{"value": "PST8PDT,M3.2.0,M11.1.0", "label": "Pacific (daylight saving)"},
			{"value": "AKST9AKDT,M3.2.0,M11.1.0", "label": "Alaska (daylight saving)"},
			{"value": "HST10", "label": "Hawaii (no daylight saving)"},
			{"value": "MST7", "label": "Arizona (no daylight saving)"},
			{"value": "AST4", "label": "Puerto Rico and US Virgin Islands"},
			{"value": "SST11", "label": "American Samoa"},
			{"value": "ChST-10", "label": "Guam and Northern Mariana Islands"},
			{"value": "CST6", "label": "Fixed UTC-06:00 (no daylight saving)"}
		];
	}

	public struct function getPreferences() {
		var rows = sql("SELECT key, value FROM settings WHERE key IN (:timezone, :start)", {
			timezone: parameter("timezone"), start: parameter("default_schedule_start")
		});
		var values = {};
		for (var row in rows) values[row.key] = row.value;
		if (!structKeyExists(values, "timezone") || !structKeyExists(values, "default_schedule_start")) {
			throw(message="Schedule preferences are missing.");
		}
		return {"timezone": values.timezone, "default_schedule_start": values.default_schedule_start, "timezones": timezones()};
	}

	public struct function savePreferences(required any timezone, required any start) {
		var errors = {};
		var validZone = false;
		if (isSimpleValue(arguments.timezone)) {
			for (var option in timezones()) {
				if (compare(option.value, toString(arguments.timezone)) == 0) validZone = true;
			}
		}
		if (!validZone) errors["timezone"] = "Select a supported US time zone.";
		if (!isSimpleValue(arguments.start) || !reFind("^([01][0-9]|2[0-3]):[0-5][0-9]$", toString(arguments.start))) {
			errors["default_schedule_start"] = "Enter a time in HH:MM format.";
		}
		if (!structIsEmpty(errors)) return {"errors": errors};

		var changedDevice = false;
		lock name="irrigation-config-write" type="exclusive" timeout=10 {
			changedDevice = compare(getPreferences().timezone, toString(arguments.timezone)) != 0;
			transaction {
				for (var item in [
					{key: "timezone", value: arguments.timezone},
					{key: "default_schedule_start", value: arguments.start}
				]) {
					sql("UPDATE settings SET value = :value, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE key = :key",
						{key: parameter(item.key), value: parameter(item.value)});
				}
				if (changedDevice) {
					sql("UPDATE settings SET value = CAST(value AS INTEGER) + 1, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE key = :key",
						{key: parameter("schedule_version")});
				}
			}
		}
		var schedules = new MODEL.ScheduleService();
		return {"ok": true, "timezone": arguments.timezone, "default_schedule_start": arguments.start,
			"sync": changedDevice ? schedules.pushToDevice() : schedules.getSyncStatus()};
	}
}
