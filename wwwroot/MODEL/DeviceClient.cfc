component output="false" {
	public struct function getAddress() {
		var setting = queryExecute("SELECT value FROM settings WHERE key = :key",
			{key: {value: "device_url", cfsqltype: "cf_sql_varchar"}}, {datasource: "irrigation"});
		return {"device_url": setting.recordCount ? setting.value[1] : ""};
	}

	public struct function setAddress(required any address) {
		var message = "Enter an HTTP or HTTPS address with a host and optional port, for example http://192.168.1.50.";
		if (!isSimpleValue(arguments.address) || !len(trim(arguments.address))) {
			return {"errors": {"device_url": message}};
		}
		var address = trim(toString(arguments.address));
		if (!reFindNoCase("^https?://", address)) address = "http://" & address;
		try {
			var uri = createObject("java", "java.net.URI").init(address);
		} catch (java.net.URISyntaxException e) {
			return {"errors": {"device_url": message}};
		}
		if (!listFindNoCase("http,https", uri.getScheme()) || isNull(uri.getHost())
			|| isNull(uri.getRawAuthority()) || !reFind("^(\[[0-9a-fA-F:.]+\]|[a-zA-Z0-9.-]+)(:[0-9]{1,5})?$", uri.getRawAuthority())
			|| uri.getPort() == 0 || uri.getPort() > 65535
			|| (!isNull(uri.getRawPath()) && len(uri.getRawPath()) && uri.getRawPath() != "/")
			|| !isNull(uri.getRawQuery()) || !isNull(uri.getRawFragment())) {
			return {"errors": {"device_url": message}};
		}
		address = reReplace(address, "/+$", "");
		var changed = false;
		lock name="irrigation-device-push" type="exclusive" timeout=30 {
			lock name="irrigation-config-write" type="exclusive" timeout=10 {
				changed = compare(getAddress().device_url, address) != 0;
				if (changed) {
					transaction {
						for (var item in [
							{key: "device_url", value: address},
							{key: "device_synced_version", value: "-1"},
							{key: "device_last_sync_at", value: ""},
							{key: "device_last_error", value: ""}
						]) {
							queryExecute("INSERT INTO settings (key, value, updated_at) VALUES (:key, :value, strftime('%Y-%m-%dT%H:%M:%SZ', 'now')) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at",
								{key: {value: item.key, cfsqltype: "cf_sql_varchar"}, value: {value: item.value, cfsqltype: "cf_sql_varchar"}},
								{datasource: "irrigation"});
						}
					}
				}
			}
		}
		return {"ok": true, "device_url": address, "changed": changed, "sync": new MODEL.ScheduleService().getSyncStatus()};
	}

	public struct function putSchedule(required struct doc) {
		return send("PUT", "/schedule", arguments.doc);
	}

	public struct function getStatus() {
		return send("GET", "/status");
	}

	public struct function run(required string source, required array steps, numeric scheduleId) {
		var body = {"source": arguments.source, "steps": arguments.steps};
		if (structKeyExists(arguments, "scheduleId")) body["schedule_id"] = arguments.scheduleId;
		return send("POST", "/run", body);
	}

	public struct function stop() {
		return send("POST", "/stop");
	}

	public struct function skip() {
		return send("POST", "/skip");
	}

	private struct function send(required string method, required string path, any body) {
		var setting = queryExecute(
			"SELECT value FROM settings WHERE key = :key",
			{key: {value: "device_url", cfsqltype: "cf_sql_varchar"}},
			{datasource: "irrigation"}
		);
		var response = {"ok": false, "statusCode": 0, "data": {}, "error": ""};
		if (!setting.recordCount || !len(trim(setting.value[1]))) {
			response.error = "Device URL is not configured.";
			return response;
		}

		var target = reReplace(trim(setting.value[1]), "/+$", "") & arguments.path;
		var hasBody = structKeyExists(arguments, "body");
		try {
			http method=arguments.method url=target timeout=5 throwOnError=false result="local.httpResult" {
				if (hasBody) {
					httpparam type="header" name="Content-Type" value="application/json";
					httpparam type="body" value=serializeJSON(arguments.body);
				}
			}
		} catch (any e) {
			response.error = "Device request failed: " & e.message;
			return response;
		}

		response.statusCode = val(httpResult.statusCode);
		if (structKeyExists(httpResult, "fileContent") && isSimpleValue(httpResult.fileContent)) {
			var content = trim(httpResult.fileContent);
			if (len(content)) {
				response.data = isJSON(content) ? deserializeJSON(content) : content;
			}
		}
		response.ok = response.statusCode >= 200 && response.statusCode < 300;
		if (!response.ok) {
			if (isStruct(response.data) && structKeyExists(response.data, "error")) {
				response.error = toString(response.data.error);
			} else if (structKeyExists(httpResult, "errorDetail") && len(trim(httpResult.errorDetail))) {
				response.error = httpResult.errorDetail;
			} else {
				response.error = "Device returned HTTP " & response.statusCode & ".";
			}
		}
		return response;
	}
}
