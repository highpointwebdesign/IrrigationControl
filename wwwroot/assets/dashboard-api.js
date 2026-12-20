"use strict";

const timezones = [
    ["EST5EDT,M3.2.0,M11.1.0", "Eastern (daylight saving)"],
    ["CST6CDT,M3.2.0,M11.1.0", "Central (daylight saving)"],
    ["MST7MDT,M3.2.0,M11.1.0", "Mountain (daylight saving)"],
    ["PST8PDT,M3.2.0,M11.1.0", "Pacific (daylight saving)"],
    ["AKST9AKDT,M3.2.0,M11.1.0", "Alaska (daylight saving)"],
    ["HST10", "Hawaii (no daylight saving)"],
    ["MST7", "Arizona (no daylight saving)"],
    ["AST4", "Puerto Rico and US Virgin Islands"],
    ["SST11", "American Samoa"],
    ["ChST-10", "Guam and Northern Mariana Islands"],
    ["CST6", "Fixed UTC-06:00 (no daylight saving)"],
].map(([value, label]) => ({ value, label }));

async function request(path, method = "GET", body) {
    const options = { method };
    if (body !== undefined) {
        options.headers = { "Content-Type": "application/json" };
        options.body = JSON.stringify(body);
    }
    const response = await fetch(`/api/${path}`, options);
    const data = await response.json();
    if (!response.ok) {
        const error = new Error(data.error || `HTTP ${response.status}`);
        error.status = response.status;
        throw error;
    }
    return data;
}

async function api(path, method = "GET", body) {
    if (["status", "run", "stop", "skip"].includes(path)) return request(path, method, body);

    // TODO: Coordinate concurrent configuration edits from different browsers.
    const config = await request("config");
    const parts = path.split("/");
    let result = { ok: true };

    if (method === "GET") {
        if (path === "zones") return { zones: config.zones, zone_count: config.zone_count };
        if (path === "schedules") return config.schedules;
        if (path === "settings/default-minutes") return { default_minutes: config.default_minutes };
        if (path === "settings/maximum-minutes") return { maximum_minutes: config.maximum_minutes };
        if (path === "settings/schedule-preferences") {
            return { timezone: config.timezone, default_schedule_start: config.default_schedule_start, timezones };
        }
    } else if (parts[0] === "zones") {
        Object.assign(config.zones.find((zone) => zone.id === Number(parts[1])), body);
    } else if (parts[0] === "schedules") {
        // TODO: Check enabled schedules for overlapping watering times.
        if (method === "POST" && parts.length === 1) {
            const id = Math.max(0, ...config.schedules.map((schedule) => schedule.id)) + 1;
            result.schedule = { id, ...body };
            config.schedules.push(result.schedule);
        } else if (method === "DELETE") {
            config.schedules = config.schedules.filter((schedule) => schedule.id !== Number(parts[1]));
        } else {
            const schedule = config.schedules.find((entry) => entry.id === Number(parts[1]));
            Object.assign(schedule, body);
        }
    } else if (path === "settings/zone-count") {
        config.zone_count = body.zone_count;
    } else if (path === "settings/schedule-preferences") {
        Object.assign(config, body);
        result = { ...result, ...body };
    } else if (path === "settings/default-minutes") {
        config.default_minutes = body.default_minutes;
        config.zones.forEach((zone) => { zone.default_minutes = Math.min(body.default_minutes, zone.max_minutes); });
        result = { ...result, default_minutes: config.default_minutes, zones: config.zones,
            limited_zone_count: config.zones.filter((zone) => zone.default_minutes < config.default_minutes).length };
    } else if (path === "settings/maximum-minutes") {
        config.maximum_minutes = body.maximum_minutes;
        config.default_minutes = Math.min(config.default_minutes, config.maximum_minutes);
        config.zones.forEach((zone) => {
            zone.max_minutes = config.maximum_minutes;
            zone.default_minutes = Math.min(zone.default_minutes, config.maximum_minutes);
        });
        let adjusted = 0;
        config.schedules.forEach((schedule) => {
            let changed = false;
            schedule.steps.forEach((step) => {
                if (step.minutes > config.maximum_minutes) {
                    step.minutes = config.maximum_minutes;
                    changed = true;
                }
            });
            if (changed) adjusted++;
        });
        result = { ...result, maximum_minutes: config.maximum_minutes, adjusted_schedules: adjusted };
    }
    config.version++;
    await request("config", "PUT", config);
    return result;
}
