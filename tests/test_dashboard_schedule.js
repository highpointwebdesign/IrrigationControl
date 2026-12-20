"use strict";

// Run with Node.js or JavaScriptCore's jsc from the project root.
const source = typeof readFile === "function"
    ? readFile("wwwroot/assets/dashboard.js")
    : require("fs").readFileSync("wwwroot/assets/dashboard.js", "utf8");

function section(start, end) {
    const first = source.indexOf(start);
    const last = source.indexOf(end, first);
    if (first < 0 || last < 0) throw new Error(`Could not find ${start}`);
    return source.slice(first, last);
}

function assert(condition, message) {
    if (!condition) throw new Error(message);
}

function makeRow(id, name) {
    const classes = new Set();
    const button = {
        dataset: { runSchedule: String(id) },
        attributes: {},
        setAttribute(name, value) { this.attributes[name] = value; },
        closest() { return row; },
    };
    const row = {
        dataset: { scheduleId: String(id) },
        classList: {
            toggle(name, enabled) { enabled ? classes.add(name) : classes.delete(name); },
            contains(name) { return classes.has(name); },
        },
        setAttribute() {},
        querySelector(selector) { return selector === "h3" ? { textContent: name } : button; },
        button,
    };
    return row;
}

const rows = [makeRow(1, "Morning"), makeRow(2, "Evening")];
const calls = [];
const warnings = [];
const testDashboard = new Function("rows", "calls", "warnings", `
    let deviceOnline = true, activeZoneId = null, activeScheduleId = null;
    let activeSource = "", activeProgram = "";
    const schedules = [
        { id: 1, name: "Morning", days: [1], zoneOrder: [1, 2], durations: { 1: 5, 2: 10 } },
        { id: 2, name: "Evening", days: [], zoneOrder: [1], durations: { 1: 5 } },
    ];
    const visibleZoneCount = 2;
    const zones = [{ inService: true }, { inService: false }];
    const document = { querySelectorAll: () => rows };
    const icon = (name) => name;
    const command = async (...args) => { calls.push(args); };
    const showWarning = (message) => { warnings.push(message); };
    let click;
    const byId = () => ({ addEventListener: (event, handler) => { click = handler; } });
    ${section("function updateRunningSchedule()", "\nfunction selectTab(")}
    ${section('byId("schedule-list").addEventListener("click"', '\nbyId("schedule-list").addEventListener("change"')}
    return {
        updateRunningSchedule,
        setStatus: (status) => {
            deviceOnline = status.online;
            activeZoneId = status.zone;
            activeScheduleId = status.scheduleId;
            activeSource = status.source || "";
            activeProgram = status.label || "";
        },
        click: (button) => click({ target: { closest: () => button } }),
    };
`)(rows, calls, warnings);

async function runTests() {
    testDashboard.updateRunningSchedule();
    assert(rows[0].button.innerHTML === "play", "Idle schedule must show play");
    assert(rows[0].button.attributes["aria-label"] === "Run now: Morning", "Idle action must be labelled");

    await testDashboard.click(rows[0].button);
    assert(calls[0][0] === "run" && calls[0][1].schedule_id === 1, "Play must run the selected schedule");
    assert(calls[0][1].steps.length === 1 && calls[0][1].steps[0].zone === 1, "Run must exclude unavailable zones");

    testDashboard.setStatus({ online: true, zone: 1, scheduleId: 2, source: "manual" });
    testDashboard.updateRunningSchedule();
    assert(rows[1].button.innerHTML === "stop", "Active schedule must show stop");
    assert(rows[1].button.attributes["aria-label"] === "Stop all zones: Evening", "Stop action must be labelled");
    assert(rows[0].button.innerHTML === "play", "Other schedules must still show play");
    await testDashboard.click(rows[1].button);
    assert(calls[1][0] === "stop" && calls[1][1] === undefined, "Stop must use the Stop All command");
    assert(warnings.length === 0, "Stopping must not validate the schedule");

    testDashboard.setStatus({ online: true, zone: 1, scheduleId: null, source: "schedule", label: "Morning" });
    testDashboard.updateRunningSchedule();
    assert(rows[0].button.innerHTML === "stop" && rows[1].button.innerHTML === "play",
        "Scheduled runs must use the existing name fallback");

    testDashboard.setStatus({ online: true, zone: null, scheduleId: null });
    testDashboard.updateRunningSchedule();
    assert(rows.every((row) => row.button.innerHTML === "play"), "Completed runs must restore play");
    testDashboard.setStatus({ online: false, zone: 1, scheduleId: 1 });
    testDashboard.updateRunningSchedule();
    assert(rows[0].button.innerHTML === "play", "Offline status must not show a stale stop action");
}

runTests().then(() => {
    if (typeof print === "function") print("Dashboard schedule tests passed.");
    else console.log("Dashboard schedule tests passed.");
}).catch((error) => {
    if (typeof print === "function") {
        print(error.stack);
        quit(1);
    } else {
        console.error(error);
        process.exitCode = 1;
    }
});
