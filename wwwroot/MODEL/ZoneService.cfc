component output="false" {
	private query function sql(required string statement, struct params={}) {
		return queryExecute(arguments.statement, arguments.params, {datasource: "irrigation"});
	}

	private struct function parameter(required any value, string type="cf_sql_varchar") {
		return {value: arguments.value, cfsqltype: arguments.type};
	}

	private boolean function integerInRange(required any value, required numeric minimum, required numeric maximum) {
		return isSimpleValue(arguments.value) && reFind("^[0-9]+$", toString(arguments.value))
			&& isNumeric(arguments.value) && arguments.value >= arguments.minimum && arguments.value <= arguments.maximum;
	}

	public array function list() {
		var rows = sql("SELECT id, name, relay_channel, enabled, max_minutes, default_minutes FROM zones ORDER BY id");
		var zones = [];
		for (var row in rows) {
			arrayAppend(zones, {"id": row.id, "name": row.name, "relay": row.relay_channel,
				"enabled": row.enabled == 1, "max_minutes": row.max_minutes, "default_minutes": row.default_minutes});
		}
		return zones;
	}

	public numeric function getZoneCount() {
		var rows = sql("SELECT value FROM settings WHERE key = :key", {key: parameter("zone_count")});
		if (!rows.recordCount || !integerInRange(rows.value[1], 1, 16)) {
			throw(message="The zone_count setting is missing or invalid.");
		}
		return val(rows.value[1]);
	}

	public numeric function getDefaultMinutes() {
		var rows = sql("SELECT value FROM settings WHERE key = :key", {key: parameter("default_zone_minutes")});
		if (!rows.recordCount || !integerInRange(rows.value[1], 1, 2147483647)) {
			throw(message="The default_zone_minutes setting is missing or invalid.");
		}
		return val(rows.value[1]);
	}

	public numeric function getMaximumMinutes() {
		var rows = sql("SELECT value FROM settings WHERE key = :key", {key: parameter("default_zone_minutes_max")});
		if (!rows.recordCount || !integerInRange(rows.value[1], 1, 2147483647)) {
			throw(message="The default_zone_minutes_max setting is missing or invalid.");
		}
		return val(rows.value[1]);
	}

	public struct function setDefaultMinutes(required any minutes) {
		if (!integerInRange(arguments.minutes, 1, 2147483647)) {
			return {"errors": {"default_minutes": "Default minutes must be a positive whole number."}};
		}
		lock name="irrigation-config-write" type="exclusive" timeout=10 {
			if (arguments.minutes > getMaximumMinutes()) {
				return {"errors": {"default_minutes": "Default minutes cannot exceed the maximum zone duration."}};
			}
			transaction {
				sql("INSERT INTO settings (key, value, updated_at) VALUES (:key, :value, strftime('%Y-%m-%dT%H:%M:%SZ', 'now')) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at",
					{key: parameter("default_zone_minutes"), value: parameter(arguments.minutes)});
				sql("UPDATE zones SET default_minutes = MIN(:minutes, max_minutes)",
					{minutes: parameter(arguments.minutes, "cf_sql_integer")});
			}
			var zones = list();
			var limited = 0;
			for (var zone in zones) {
				if (zone.max_minutes < arguments.minutes) limited++;
			}
			return {"ok": true, "default_minutes": val(arguments.minutes), "limited_zone_count": limited, "zones": zones};
		}
	}

	public struct function setMaximumMinutes(required any minutes) {
		if (!integerInRange(arguments.minutes, 1, 2147483647)) {
			return {"errors": {"maximum_minutes": "Maximum minutes must be a positive whole number."}};
		}
		var changedDevice = false;
		var adjustedSchedules = 0;
		lock name="irrigation-config-write" type="exclusive" timeout=10 {
			var changes = sql("SELECT COUNT(*) AS count FROM zones WHERE max_minutes != :minutes",
				{minutes: parameter(arguments.minutes, "cf_sql_integer")});
			var affected = sql("SELECT COUNT(DISTINCT schedule_id) AS count FROM schedule_zones WHERE minutes > :minutes",
				{minutes: parameter(arguments.minutes, "cf_sql_integer")});
			adjustedSchedules = affected.count[1];
			changedDevice = changes.count[1] > 0 || adjustedSchedules > 0;
			transaction {
				sql("UPDATE settings SET value = :value, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE key = :key",
					{key: parameter("default_zone_minutes_max"), value: parameter(arguments.minutes)});
				sql("UPDATE settings SET value = :value, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE key = :key AND CAST(value AS INTEGER) > :limit",
					{key: parameter("default_zone_minutes"), value: parameter(arguments.minutes), limit: parameter(arguments.minutes, "cf_sql_integer")});
				sql("UPDATE schedules SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE id IN (SELECT schedule_id FROM schedule_zones WHERE minutes > :minutes)",
					{minutes: parameter(arguments.minutes, "cf_sql_integer")});
				sql("UPDATE schedule_zones SET minutes = :minutes WHERE minutes > :limit",
					{minutes: parameter(arguments.minutes, "cf_sql_integer"), limit: parameter(arguments.minutes, "cf_sql_integer")});
				sql("UPDATE zones SET max_minutes = :minutes, default_minutes = MIN(default_minutes, :limit)",
					{minutes: parameter(arguments.minutes, "cf_sql_integer"), limit: parameter(arguments.minutes, "cf_sql_integer")});
				if (changedDevice) bumpVersion();
			}
		}
		var schedules = new MODEL.ScheduleService();
		return {"ok": true, "maximum_minutes": val(arguments.minutes), "adjusted_schedules": adjustedSchedules,
			"sync": changedDevice ? schedules.pushToDevice() : schedules.getSyncStatus()};
	}

	private void function bumpVersion() {
		sql("UPDATE settings SET value = CAST(value AS INTEGER) + 1, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE key = :key",
			{key: parameter("schedule_version")});
	}

	public struct function update(required numeric id, required any name, required any enabled, required any max_minutes, any default_minutes) {
		var errors = {};
		if (!isSimpleValue(arguments.name) || !len(trim(arguments.name))) errors["name"] = "Name is required.";
		if (!isBoolean(arguments.enabled)) errors["enabled"] = "Enabled must be a boolean.";
		if (!integerInRange(arguments.max_minutes, 1, 2147483647)) errors["max_minutes"] = "Maximum minutes must be a positive integer.";
		if (structKeyExists(arguments, "default_minutes") && !integerInRange(arguments.default_minutes, 1, 2147483647)) {
			errors["default_minutes"] = "Default minutes must be positive and no greater than the maximum.";
		}
		if (!structIsEmpty(errors)) return {"ok": false, "errors": errors};

		var changedDevice = false;
		lock name="irrigation-config-write" type="exclusive" timeout=10 {
			var rows = sql("SELECT id, enabled, max_minutes, default_minutes FROM zones WHERE id = :id", {id: parameter(arguments.id, "cf_sql_integer")});
			if (!rows.recordCount) return {"ok": false, "notFound": true};
			var defaultMinutes = structKeyExists(arguments, "default_minutes") ? arguments.default_minutes : min(rows.default_minutes[1], arguments.max_minutes);
			if (defaultMinutes > arguments.max_minutes) {
				if (arguments.max_minutes < rows.max_minutes[1] && defaultMinutes == rows.default_minutes[1]) {
					defaultMinutes = arguments.max_minutes;
				} else {
					return {"ok": false, "errors": {"default_minutes": "Default minutes must be positive and no greater than the maximum."}};
				}
			}
			changedDevice = (rows.enabled[1] == 1) != arguments.enabled || rows.max_minutes[1] != arguments.max_minutes;
			transaction {
				sql("UPDATE zones SET name = :name, enabled = :enabled, max_minutes = :max, default_minutes = :default_minutes WHERE id = :id", {
					name: parameter(trim(arguments.name)), enabled: parameter(arguments.enabled ? 1 : 0, "cf_sql_integer"),
					max: parameter(arguments.max_minutes, "cf_sql_integer"), default_minutes: parameter(defaultMinutes, "cf_sql_integer"),
					id: parameter(arguments.id, "cf_sql_integer")
				});
				if (arguments.max_minutes < rows.max_minutes[1]) {
					sql("UPDATE schedules SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE id IN (SELECT schedule_id FROM schedule_zones WHERE zone_id = :id AND minutes > :max)", {
						id: parameter(arguments.id, "cf_sql_integer"), max: parameter(arguments.max_minutes, "cf_sql_integer")
					});
					sql("UPDATE schedule_zones SET minutes = :max WHERE zone_id = :id AND minutes > :limit", {
						max: parameter(arguments.max_minutes, "cf_sql_integer"), id: parameter(arguments.id, "cf_sql_integer"),
						limit: parameter(arguments.max_minutes, "cf_sql_integer")
					});
				}
				if (changedDevice) bumpVersion();
			}
		}
		var schedules = new MODEL.ScheduleService();
		return {"ok": true, "sync": changedDevice ? schedules.pushToDevice() : schedules.getSyncStatus()};
	}

	public struct function setZoneCount(required any count) {
		if (!integerInRange(arguments.count, 1, 16)) {
			return {"ok": false, "errors": {"zone_count": "Zone count must be an integer from 1 to 16."}};
		}
		lock name="irrigation-config-write" type="exclusive" timeout=10 {
			if (getZoneCount() == arguments.count) return {"ok": true, "sync": new MODEL.ScheduleService().getSyncStatus()};
			transaction {
				sql("UPDATE settings SET value = :count, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE key = :key", {
					count: parameter(arguments.count), key: parameter("zone_count")
				});
				bumpVersion();
			}
		}
		return {"ok": true, "sync": new MODEL.ScheduleService().pushToDevice()};
	}
}
