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

	private string function setting(required string key) {
		var rows = sql("SELECT value FROM settings WHERE key = :key", {key: parameter(arguments.key)});
		if (!rows.recordCount) {
			throw(message="Missing required setting: " & arguments.key);
		}
		return rows.value[1];
	}

	private void function bumpVersion() {
		sql("UPDATE settings SET value = CAST(value AS INTEGER) + 1, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE key = :key",
			{key: parameter("schedule_version")});
	}

	public array function list() {
		var schedules = sql("SELECT id, name, start_time, enabled, created_at, updated_at FROM schedules ORDER BY id");
		var days = sql("SELECT schedule_id, dow FROM schedule_days ORDER BY schedule_id, dow");
		var steps = sql("SELECT schedule_id, zone_id, minutes FROM schedule_zones ORDER BY schedule_id, position");
		var result = [];
		var indexes = {};
		for (var row in schedules) {
			var item = {
				"id": row.id, "name": row.name, "start": row.start_time,
				"enabled": row.enabled == 1, "created_at": row.created_at,
				"updated_at": row.updated_at, "days": [], "steps": []
			};
			arrayAppend(result, item);
			indexes[toString(row.id)] = arrayLen(result);
		}
		for (var row in days) {
			arrayAppend(result[indexes[toString(row.schedule_id)]].days, row.dow);
		}
		for (var row in steps) {
			arrayAppend(result[indexes[toString(row.schedule_id)]].steps, {"zone": row.zone_id, "minutes": row.minutes});
		}
		return result;
	}

	public struct function get(required numeric id) {
		for (var item in list()) {
			if (item.id == arguments.id) return item;
		}
		return {};
	}

	private struct function validate(required struct schedule) {
		var errors = {};
		if (!structKeyExists(arguments.schedule, "name") || !isSimpleValue(arguments.schedule.name)
			|| !len(trim(arguments.schedule.name))) {
			errors["name"] = "Name is required.";
		}
		if (!structKeyExists(arguments.schedule, "start") || !isSimpleValue(arguments.schedule.start)
			|| !reFind("^([01][0-9]|2[0-3]):[0-5][0-9]$", toString(arguments.schedule.start))) {
			errors["start"] = "Enter a time in HH:MM format.";
		}
		if (structKeyExists(arguments.schedule, "enabled") && !isBoolean(arguments.schedule.enabled)) {
			errors["enabled"] = "Enabled must be a boolean.";
		}
		if (!structKeyExists(arguments.schedule, "days") || !isArray(arguments.schedule.days)
			|| !arrayLen(arguments.schedule.days)) {
			errors["days"] = "Select at least one day.";
		} else {
			var seenDays = {};
			for (var day in arguments.schedule.days) {
				if (!integerInRange(day, 0, 6) || structKeyExists(seenDays, toString(day))) {
					errors["days"] = "Days must be unique integers from 0 to 6.";
					break;
				}
				seenDays[toString(day)] = true;
			}
		}
		if (!structKeyExists(arguments.schedule, "steps") || !isArray(arguments.schedule.steps)
			|| !arrayLen(arguments.schedule.steps)) {
			errors["steps"] = "Select at least one zone.";
		} else {
			var zones = sql("SELECT id, max_minutes FROM zones");
			var caps = {};
			var seenZones = {};
			for (var zone in zones) caps[toString(zone.id)] = zone.max_minutes;
			for (var step in arguments.schedule.steps) {
				if (!isStruct(step) || !structKeyExists(step, "zone") || !integerInRange(step.zone, 1, 16)
					|| !structKeyExists(caps, toString(step.zone)) || structKeyExists(seenZones, toString(step.zone))) {
					errors["steps"] = "Select existing zones without duplicates.";
					break;
				}
				if (!structKeyExists(step, "minutes") || !integerInRange(step.minutes, 1, caps[toString(step.zone)])) {
					errors["steps"] = "Each duration must be positive and within its zone's maximum.";
					break;
				}
				seenZones[toString(step.zone)] = true;
			}
		}
		return errors;
	}

	private array function weeklyStarts(required struct schedule) {
		var starts = [];
		var minutes = val(listFirst(arguments.schedule.start, ":")) * 60 + val(listLast(arguments.schedule.start, ":"));
		for (var day in arguments.schedule.days) arrayAppend(starts, day * 1440 + minutes);
		return starts;
	}

	private numeric function duration(required struct schedule) {
		var total = 0;
		for (var step in arguments.schedule.steps) total += step.minutes;
		return total;
	}

	private boolean function intervalsOverlap(required numeric startA, required numeric durationA, required numeric startB, required numeric durationB) {
		for (var shift in [-10080, 0, 10080]) {
			var shifted = arguments.startB + shift;
			if (arguments.startA < shifted + arguments.durationB && shifted < arguments.startA + arguments.durationA) return true;
		}
		return false;
	}

	private struct function validateOverlap(required struct schedule, numeric excludeId=0) {
		var starts = weeklyStarts(arguments.schedule);
		var minutes = duration(arguments.schedule);
		if (minutes > 10080) return {"start": "The schedule overlaps its next weekly run."};
		for (var i = 1; i <= arrayLen(starts); i++) {
			for (var j = i + 1; j <= arrayLen(starts); j++) {
				if (intervalsOverlap(starts[i], minutes, starts[j], minutes)) {
					return {"start": "The schedule overlaps another of its own runs."};
				}
			}
		}
		for (var other in list()) {
			if (!other.enabled || other.id == arguments.excludeId) continue;
			var otherMinutes = duration(other);
			for (var start in starts) {
				for (var otherStart in weeklyStarts(other)) {
					if (intervalsOverlap(start, minutes, otherStart, otherMinutes)) {
						return {"start": "Schedule overlaps with " & other.name & "."};
					}
				}
			}
		}
		return {};
	}

	public struct function save(required struct schedule) {
		var outcome = {};
		lock name="irrigation-config-write" type="exclusive" timeout=10 {
			var errors = validate(arguments.schedule);
			if (!structIsEmpty(errors)) return {"ok": false, "errors": errors};
			var hasId = structKeyExists(arguments.schedule, "id");
			if (hasId && !integerInRange(arguments.schedule.id, 1, 2147483647)) {
				return {"ok": false, "errors": {"id": "Invalid schedule ID."}};
			}
			var previous = hasId ? get(arguments.schedule.id) : {};
			if (hasId && structIsEmpty(previous)) return {"ok": false, "notFound": true};
			var enabled = structKeyExists(arguments.schedule, "enabled") ? arguments.schedule.enabled : (hasId ? previous.enabled : true);
			var id = hasId ? arguments.schedule.id : 0;
			if (enabled) {
				errors = validateOverlap(arguments.schedule, id);
				if (!structIsEmpty(errors)) return {"ok": false, "errors": errors};
			}
			transaction {
				if (hasId) {
					sql("UPDATE schedules SET name = :name, start_time = :start, enabled = :enabled, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE id = :id", {
						name: parameter(trim(arguments.schedule.name)), start: parameter(arguments.schedule.start),
						enabled: parameter(enabled ? 1 : 0, "cf_sql_integer"), id: parameter(id, "cf_sql_integer")
					});
					sql("DELETE FROM schedule_days WHERE schedule_id = :id", {id: parameter(id, "cf_sql_integer")});
					sql("DELETE FROM schedule_zones WHERE schedule_id = :id", {id: parameter(id, "cf_sql_integer")});
				} else {
					sql("INSERT INTO schedules (name, start_time, enabled, updated_at) VALUES (:name, :start, :enabled, strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))", {
						name: parameter(trim(arguments.schedule.name)), start: parameter(arguments.schedule.start),
						enabled: parameter(enabled ? 1 : 0, "cf_sql_integer")
					});
					id = sql("SELECT last_insert_rowid() AS id").id[1];
				}
				for (var day in arguments.schedule.days) {
					sql("INSERT INTO schedule_days (schedule_id, dow) VALUES (:id, :day)", {
						id: parameter(id, "cf_sql_integer"), day: parameter(day, "cf_sql_integer")
					});
				}
				var position = 0;
				for (var step in arguments.schedule.steps) {
					position++;
					sql("INSERT INTO schedule_zones (schedule_id, zone_id, position, minutes) VALUES (:id, :zone, :position, :minutes)", {
						id: parameter(id, "cf_sql_integer"), zone: parameter(step.zone, "cf_sql_integer"),
						position: parameter(position, "cf_sql_integer"), minutes: parameter(step.minutes, "cf_sql_integer")
					});
				}
				bumpVersion();
			}
			outcome = {"ok": true, "schedule": get(id)};
		}
		outcome["sync"] = pushToDevice();
		return outcome;
	}

	public struct function delete(required numeric id) {
		lock name="irrigation-config-write" type="exclusive" timeout=10 {
			if (structIsEmpty(get(arguments.id))) return {"ok": false, "notFound": true};
			transaction {
				sql("DELETE FROM schedules WHERE id = :id", {id: parameter(arguments.id, "cf_sql_integer")});
				bumpVersion();
			}
		}
		return {"ok": true, "sync": pushToDevice()};
	}

	public struct function setEnabled(required numeric id, required boolean enabled) {
		lock name="irrigation-config-write" type="exclusive" timeout=10 {
			var item = get(arguments.id);
			if (structIsEmpty(item)) return {"ok": false, "notFound": true};
			if (item.enabled == arguments.enabled) return {"ok": true, "schedule": item, "sync": getSyncStatus()};
			if (arguments.enabled) {
				var errors = validateOverlap(item, arguments.id);
				if (!structIsEmpty(errors)) return {"ok": false, "errors": errors};
			}
			transaction {
				sql("UPDATE schedules SET enabled = :enabled, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE id = :id", {
					enabled: parameter(arguments.enabled ? 1 : 0, "cf_sql_integer"), id: parameter(arguments.id, "cf_sql_integer")
				});
				bumpVersion();
			}
		}
		return {"ok": true, "schedule": get(arguments.id), "sync": pushToDevice()};
	}

	public struct function buildDeviceDocument() {
		var count = val(setting("zone_count"));
		var zoneRows = sql("SELECT id, relay_channel, enabled, max_minutes FROM zones WHERE id <= :count ORDER BY id",
			{count: parameter(count, "cf_sql_integer")});
		var zones = [];
		var available = {};
		for (var zone in zoneRows) {
			arrayAppend(zones, {"id": zone.id, "relay": zone.relay_channel, "enabled": zone.enabled == 1, "max_minutes": zone.max_minutes});
			if (zone.enabled == 1) available[toString(zone.id)] = true;
		}
		var schedules = [];
		for (var item in list()) {
			if (!item.enabled) continue;
			var steps = [];
			for (var step in item.steps) {
				if (structKeyExists(available, toString(step.zone))) arrayAppend(steps, step);
			}
			if (arrayLen(steps)) {
				arrayAppend(schedules, {"id": item.id, "name": item.name, "enabled": true,
					"start": item.start, "days": item.days, "steps": steps});
			}
		}
		return {"version": val(setting("schedule_version")), "tz": setting("timezone"), "zone_count": count,
			"zones": zones, "schedules": schedules};
	}

	public struct function pushToDevice() {
		lock name="irrigation-device-push" type="exclusive" timeout=30 {
			lock name="irrigation-config-write" type="exclusive" timeout=10 {
				var doc = buildDeviceDocument();
			}
			var result = new MODEL.DeviceClient().putSchedule(doc);
			var acknowledged = result.ok && isStruct(result.data) && structKeyExists(result.data, "ok")
				&& isBoolean(result.data.ok) && result.data.ok && structKeyExists(result.data, "version")
				&& isNumeric(result.data.version) && result.data.version == doc.version;
			var message = acknowledged ? "" : (len(result.error) ? result.error : "Device did not acknowledge the submitted schedule version.");
			transaction {
				if (acknowledged) {
					sql("INSERT INTO settings (key, value, updated_at) VALUES (:key, :value, strftime('%Y-%m-%dT%H:%M:%SZ', 'now')) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at",
						{key: parameter("device_synced_version"), value: parameter(doc.version)});
				}
				sql("INSERT INTO settings (key, value, updated_at) VALUES (:key, strftime('%Y-%m-%dT%H:%M:%SZ', 'now'), strftime('%Y-%m-%dT%H:%M:%SZ', 'now')) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at",
					{key: parameter("device_last_sync_at")});
				sql("INSERT INTO settings (key, value, updated_at) VALUES (:key, :value, strftime('%Y-%m-%dT%H:%M:%SZ', 'now')) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at",
					{key: parameter("device_last_error"), value: parameter(message)});
			}
			var status = getSyncStatus();
			status["ok"] = acknowledged;
			return status;
		}
	}

	public struct function getSyncStatus() {
		var rows = sql("SELECT key, value FROM settings WHERE key IN (:version, :synced, :at, :error)", {
			version: parameter("schedule_version"), synced: parameter("device_synced_version"),
			at: parameter("device_last_sync_at"), error: parameter("device_last_error")
		});
		var values = {};
		for (var row in rows) values[row.key] = row.value;
		if (!structKeyExists(values, "schedule_version")) throw(message="Missing required setting: schedule_version");
		var synced = structKeyExists(values, "device_synced_version") ? val(values.device_synced_version) : -1;
		var lastError = structKeyExists(values, "device_last_error") ? values.device_last_error : "";
		return {"schedule_version": val(values.schedule_version), "synced_version": synced,
			"inSync": synced >= 0 && synced == val(values.schedule_version) && !len(lastError),
			"lastSyncAt": structKeyExists(values, "device_last_sync_at") ? values.device_last_sync_at : "",
			"lastError": lastError};
	}
}
