"use strict";

const source = typeof readFile === "function"
    ? readFile("wwwroot/assets/dashboard-api.js")
    : require("fs").readFileSync("wwwroot/assets/dashboard-api.js", "utf8");

const test = new Function(`
    let config = {
        version: 1, timezone: "CST6", default_schedule_start: "06:00",
        zone_count: 2, default_minutes: 5, maximum_minutes: 40,
        zones: [
            {id: 1, name: "One", relay_channel: 1, enabled: true, max_minutes: 40, default_minutes: 5},
            {id: 2, name: "Two", relay_channel: 2, enabled: true, max_minutes: 40, default_minutes: 5}
        ],
        schedules: [{id: 3, name: "Morning", enabled: true, start: "06:00", days: [1],
            steps: [{zone: 2, minutes: 20}, {zone: 1, minutes: 10}]}]
    };
    const calls = [];
    async function fetch(path, options) {
        calls.push([path, options.method]);
        if (path === "/api/config" && options.method === "PUT") config = JSON.parse(options.body);
        const data = path === "/api/config" ? JSON.parse(JSON.stringify(config)) : {online: true};
        return {ok: true, json: async () => data};
    }
    ${source}
    return {api, calls, configuration: () => config};
`)();

function assert(condition, message) {
    if (!condition) throw new Error(message);
}

async function runTests() {
    const zones = await test.api("zones");
    assert(zones.zone_count === 2 && zones.zones[1].name === "Two", "Load zones from controller");
    const schedule = {name: "Evening", start: "18:00", enabled: true, days: [3],
        steps: [{zone: 2, minutes: 15}]};
    const created = await test.api("schedules", "POST", schedule);
    assert(created.schedule.id === 4 && test.configuration().schedules.length === 2, "Create schedule");
    await test.api("schedules/4/enable", "POST", {enabled: false});
    assert(!test.configuration().schedules[1].enabled, "Disable schedule");
    await test.api("settings/maximum-minutes", "PUT", {maximum_minutes: 12});
    assert(test.configuration().schedules[0].steps[0].minutes === 12, "Shorten scheduled durations");
    assert(test.configuration().zones[0].max_minutes === 12, "Apply maximum to zones");
    await test.api("zones/1", "PUT", {name: "Front", enabled: false, max_minutes: 12, default_minutes: 5});
    assert(test.configuration().zones[0].name === "Front" && !test.configuration().zones[0].enabled,
        "Save zone changes");
    await test.api("schedules/4", "DELETE");
    assert(test.configuration().schedules.length === 1, "Delete schedule");
    await test.api("run", "POST", {source: "manual", steps: [{zone: 2, minutes: 5}]});
    assert(test.calls.some(([path, method]) => path === "/api/run" && method === "POST"),
        "Send commands directly to controller");
}

runTests().then(() => {
    if (typeof print === "function") print("Dashboard API tests passed.");
    else console.log("Dashboard API tests passed.");
}).catch((error) => {
    if (typeof print === "function") { print(error.stack); quit(1); }
    else { console.error(error); process.exitCode = 1; }
});
