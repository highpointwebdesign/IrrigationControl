"use strict";

const source = typeof readFile === "function"
    ? readFile("wwwroot/assets/dashboard.js")
    : require("fs").readFileSync("wwwroot/assets/dashboard.js", "utf8");
const start = source.indexOf("function formatTimer(");
const end = source.indexOf("\nasync function command(", start);
if (start < 0 || end < 0) throw new Error("Timer functions not found");

const timers = new Function(`
    const elements = {};
    const byId = (id) => elements[id] ||= {};
    const document = { querySelectorAll: () => [] };
    const Date = { now: () => 150000 };
    let activeZoneId = 1, deviceOnline = true, activeProgram = "Morning";
    let zoneStartedAt = 130000, runStartedAt = 20000, zoneEndsAt = 180000;
    let zones = [{id: 1, name: "Front garden"}], runQueue = [];
    ${source.slice(start, end)}
    return {
        updateStatus,
        elements,
        idle: () => { activeZoneId = null; },
        missing: () => { activeZoneId = 1; zoneStartedAt = runStartedAt = null; },
        rename: (name) => { zones[0].name = name; },
    };
`)();

function assert(condition, message) {
    if (!condition) throw new Error(message);
}

timers.updateStatus();
assert(timers.elements["active-zone"].textContent === "Front garden", "Show the active zone name");
assert(timers.elements["zone-running-time"].textContent === "00:20", "Show elapsed time for current zone");
assert(timers.elements["running-time"].textContent === "02:10", "Show elapsed time for the complete run");
timers.rename("Side garden");
timers.updateStatus();
assert(timers.elements["active-zone"].textContent === "Side garden", "Reflect a renamed active zone");
timers.idle();
timers.updateStatus();
assert(timers.elements["active-zone"].textContent === "--", "Clear the active zone name when idle");
assert(timers.elements["zone-running-time"].textContent === "--", "Clear zone timer when idle");
assert(timers.elements["running-time"].textContent === "--", "Clear total timer when idle");
timers.missing();
timers.updateStatus();
assert(timers.elements["running-time"].textContent === "--", "Do not invent elapsed time for older firmware");
if (typeof print === "function") print("Dashboard timer tests passed.");
else console.log("Dashboard timer tests passed.");
