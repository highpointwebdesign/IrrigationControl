<cfscript>
function respond(required any data, numeric code=200) {
	header statuscode=arguments.code;
	content type="application/json; charset=utf-8";
	writeOutput(serializeJSON(arguments.data));
	abort;
}

function requestBody() {
	var raw = getHttpRequestData().content;
	if (!isSimpleValue(raw) || !len(trim(raw)) || !isJSON(raw)) {
		respond({"errors": {"body": "A JSON object is required."}}, 400);
	}
	var body = deserializeJSON(raw);
	if (!isStruct(body)) respond({"errors": {"body": "A JSON object is required."}}, 400);
	return body;
}

function serviceResponse(required struct result, numeric successCode=200) {
	if (structKeyExists(arguments.result, "errors")) respond({"errors": arguments.result.errors}, 422);
	if (structKeyExists(arguments.result, "notFound")) respond({"error": "Not found."}, 404);
	respond(arguments.result, arguments.successCode);
}

function integerInRange(required any value, required numeric minimum, required numeric maximum) {
	return isSimpleValue(arguments.value) && reFind("^[0-9]+$", toString(arguments.value))
		&& isNumeric(arguments.value) && arguments.value >= arguments.minimum && arguments.value <= arguments.maximum;
}

function sendDeviceResult(required struct result) {
	if (!arguments.result.ok) respond({"error": arguments.result.error}, 502);
	if (isStruct(arguments.result.data) && structKeyExists(arguments.result.data, "ok")
		&& isBoolean(arguments.result.data.ok) && !arguments.result.data.ok) {
		var error = structKeyExists(arguments.result.data, "error") ? arguments.result.data.error : "Device rejected the command.";
		respond({"error": error}, 502);
	}
	respond({"ok": true, "data": arguments.result.data});
}

try {
	path = structKeyExists(cgi, "path_info") ? cgi.path_info : "";
	path = reReplace(path, "^/api\.cfm", "", "one");
	parts = listToArray(path, "/");
	method = uCase(cgi.request_method);
	scheduleService = new MODEL.ScheduleService();
	zoneService = new MODEL.ZoneService();
	settingsService = new MODEL.SettingsService();
	device = new MODEL.DeviceClient();

	if (arrayLen(parts) && parts[1] == "schedules") {
		if (arrayLen(parts) == 1 && method == "GET") respond(scheduleService.list());
		if (arrayLen(parts) == 1 && method == "POST") {
			body = requestBody();
			if (structKeyExists(body, "id")) respond({"errors": {"id": "Do not provide an ID when creating a schedule."}}, 422);
			serviceResponse(scheduleService.save(body), 201);
		}
		if (arrayLen(parts) >= 2 && integerInRange(parts[2], 1, 2147483647)) {
			id = val(parts[2]);
			if (arrayLen(parts) == 2 && method == "GET") {
				item = scheduleService.get(id);
				if (structIsEmpty(item)) respond({"error": "Not found."}, 404);
				respond(item);
			}
			if (arrayLen(parts) == 2 && method == "PUT") {
				body = requestBody();
				body["id"] = id;
				serviceResponse(scheduleService.save(body));
			}
			if (arrayLen(parts) == 2 && method == "DELETE") serviceResponse(scheduleService.delete(id));
			if (arrayLen(parts) == 3 && parts[3] == "enable" && method == "POST") {
				body = requestBody();
				if (!structKeyExists(body, "enabled") || !isBoolean(body.enabled)) {
					respond({"errors": {"enabled": "Enabled must be a boolean."}}, 422);
				}
				serviceResponse(scheduleService.setEnabled(id, body.enabled));
			}
		}
	}

	if (arrayLen(parts) && parts[1] == "zones") {
		if (arrayLen(parts) == 1 && method == "GET") respond({"zones": zoneService.list(), "zone_count": zoneService.getZoneCount()});
		if (arrayLen(parts) == 2 && integerInRange(parts[2], 1, 16)) {
			id = val(parts[2]);
			if (method == "GET") {
				for (zone in zoneService.list()) if (zone.id == id) respond(zone);
				respond({"error": "Not found."}, 404);
			}
			if (method == "PUT") {
				body = requestBody();
				errors = {};
				for (field in ["name", "enabled", "max_minutes"]) {
					if (!structKeyExists(body, field)) errors[field] = "This field is required.";
				}
				if (!structIsEmpty(errors)) respond({"errors": errors}, 422);
				if (structKeyExists(body, "default_minutes")) {
					serviceResponse(zoneService.update(id, body.name, body.enabled, body.max_minutes, body.default_minutes));
				}
				serviceResponse(zoneService.update(id, body.name, body.enabled, body.max_minutes));
			}
		}
	}

	if (arrayLen(parts) == 2 && parts[1] == "settings" && parts[2] == "zone-count" && method == "PUT") {
		body = requestBody();
		if (!structKeyExists(body, "zone_count")) respond({"errors": {"zone_count": "Zone count is required."}}, 422);
		serviceResponse(zoneService.setZoneCount(body.zone_count));
	}
	if (arrayLen(parts) == 2 && parts[1] == "settings" && parts[2] == "default-minutes") {
		if (method == "GET") respond({"default_minutes": zoneService.getDefaultMinutes()});
		if (method == "PUT") {
			body = requestBody();
			if (!structKeyExists(body, "default_minutes")) respond({"errors": {"default_minutes": "Default minutes are required."}}, 422);
			serviceResponse(zoneService.setDefaultMinutes(body.default_minutes));
		}
	}
	if (arrayLen(parts) == 2 && parts[1] == "settings" && parts[2] == "maximum-minutes") {
		if (method == "GET") respond({"maximum_minutes": zoneService.getMaximumMinutes()});
		if (method == "PUT") {
			body = requestBody();
			if (!structKeyExists(body, "maximum_minutes")) respond({"errors": {"maximum_minutes": "Maximum minutes are required."}}, 422);
			serviceResponse(zoneService.setMaximumMinutes(body.maximum_minutes));
		}
	}
	if (arrayLen(parts) == 2 && parts[1] == "settings" && parts[2] == "schedule-preferences") {
		if (method == "GET") respond(settingsService.getPreferences());
		if (method == "PUT") {
			body = requestBody();
			errors = {};
			if (!structKeyExists(body, "timezone")) errors["timezone"] = "Time zone is required.";
			if (!structKeyExists(body, "default_schedule_start")) errors["default_schedule_start"] = "Default start time is required.";
			if (!structIsEmpty(errors)) respond({"errors": errors}, 422);
			serviceResponse(settingsService.savePreferences(body.timezone, body.default_schedule_start));
		}
	}
	if (arrayLen(parts) == 2 && parts[1] == "settings" && parts[2] == "device-url") {
		if (method == "GET") respond(device.getAddress());
		if (method == "PUT") {
			body = requestBody();
			if (!structKeyExists(body, "device_url")) respond({"errors": {"device_url": "Device address is required."}}, 422);
			serviceResponse(device.setAddress(body.device_url));
		}
	}
	if (arrayLen(parts) == 1 && parts[1] == "sync-status" && method == "GET") respond(scheduleService.getSyncStatus());
	if (arrayLen(parts) == 1 && parts[1] == "sync" && method == "POST") {
		sync = scheduleService.pushToDevice();
		respond(sync, sync.ok ? 200 : 502);
	}
	if (arrayLen(parts) == 1 && parts[1] == "status" && method == "GET") {
		result = device.getStatus();
		if (!result.ok && result.statusCode == 0) respond({"online": false});
		if (!result.ok) respond({"error": result.error}, 502);
		if (!isStruct(result.data) || !result.data.containsKey("active") || !structKeyExists(result.data, "queue")
			|| !isArray(result.data.queue)) {
			respond({"error": "Device returned an invalid status document."}, 502);
		}
		status = createObject("java", "java.util.LinkedHashMap").init();
		status.putAll(result.data);
		status.put("online", true);
		respond(status);
	}
	if (arrayLen(parts) == 1 && parts[1] == "run" && method == "POST") {
		body = requestBody();
		errors = {};
		if (!structKeyExists(body, "source") || !isSimpleValue(body.source) || !listFind("manual,run_all", body.source)) {
			errors["source"] = "Source must be manual or run_all.";
		}
		if (structKeyExists(body, "schedule_id") && (!integerInRange(body.schedule_id, 1, 2147483647)
			|| !structKeyExists(body, "source") || !isSimpleValue(body.source) || body.source != "manual")) {
			errors["schedule_id"] = "Schedule ID must be a positive integer for a manual run.";
		}
		if (!structKeyExists(body, "steps") || !isArray(body.steps) || !arrayLen(body.steps)) {
			errors["steps"] = "At least one step is required.";
		} else {
			available = {};
			for (zone in zoneService.list()) {
				if (zone.enabled && zone.id <= zoneService.getZoneCount()) available[toString(zone.id)] = zone.max_minutes;
			}
			seen = {};
			for (step in body.steps) {
				if (!isStruct(step) || !structKeyExists(step, "zone") || !integerInRange(step.zone, 1, 16)
					|| !structKeyExists(available, toString(step.zone)) || structKeyExists(seen, toString(step.zone))
					|| !structKeyExists(step, "minutes") || !integerInRange(step.minutes, 1, available[toString(step.zone)])) {
					errors["steps"] = "Steps must use distinct, available zones and durations within their limits.";
					break;
				}
				seen[toString(step.zone)] = true;
			}
		}
		if (!structIsEmpty(errors)) respond({"errors": errors}, 422);
		if (structKeyExists(body, "schedule_id")) sendDeviceResult(device.run(body.source, body.steps, val(body.schedule_id)));
		sendDeviceResult(device.run(body.source, body.steps));
	}
	if (arrayLen(parts) == 1 && parts[1] == "stop" && method == "POST") sendDeviceResult(device.stop());
	if (arrayLen(parts) == 1 && parts[1] == "skip" && method == "POST") sendDeviceResult(device.skip());
	respond({"error": "Not found."}, 404);
} catch (any e) {
	writeLog(file="application", type="error", text="Irrigation API: " & e.message & " " & e.detail);
	respond({"error": "An internal error occurred."}, 500);
}
</cfscript>
