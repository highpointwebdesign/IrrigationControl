"use strict";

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

const stepper = new Function(`
    let click;
    const document = {addEventListener: (type, handler) => { click = handler; }};
    const icon = () => "";
    class Event { constructor(type) { this.type = type; } }
    ${section("function durationStepper(", "\nfunction renderZones(")}
    return {click};
`)();

const events = [];
const input = {
    value: "2",
    stepUp() { this.value = String(Math.min(3, Number(this.value) + 1)); },
    stepDown() { this.value = String(Math.max(1, Number(this.value) - 1)); },
    dispatchEvent(event) { events.push(event.type); },
};
const fieldset = {querySelector: () => input};
function clickStep(direction) {
    const button = {dataset: {durationStep: direction}, closest: () => fieldset};
    stepper.click({target: {closest: () => button}});
}
clickStep("1");
assert(input.value === "3" && events.join(",") === "input,change", "Plus updates the value and emits events");
clickStep("1");
assert(events.length === 2, "A click at the maximum does not save again");
clickStep("-1");
assert(input.value === "2" && events.length === 4, "Minus updates the value and emits events");

const manual = new Function(`
    let change, finishSave, call;
    const zone = {id: 1, name: "Front", inService: true, max_minutes: 40, duration: 5};
    const zones = [zone];
    const byId = () => ({addEventListener: (type, handler) => { change = handler; }});
    const zoneBody = (zone, overrides) => ({...overrides});
    const api = (...args) => { call = args; return new Promise((resolve) => { finishSave = resolve; }); };
    const reportError = () => { throw new Error("Unexpected save error"); };
    ${section('byId("zone-grid").addEventListener("change"', "\nfunction openScheduleEditor(")}
    return {change, zone, call: () => call, finish: () => finishSave()};
`)();

async function runTests() {
    const control = {disabled: false};
    const target = {
        value: "6", dataset: {duration: "1"}, validity: {valid: true},
        matches: () => true, closest: () => control,
    };
    const saving = manual.change({target});
    assert(control.disabled, "Prevent another step while saving");
    assert(manual.call()[2].default_minutes === 6, "Save the chosen manual duration");
    manual.finish();
    await saving;
    assert(manual.zone.duration === 6 && !control.disabled, "Keep saved duration and re-enable the stepper");
}

runTests().then(() => {
    if (typeof print === "function") print("Dashboard stepper tests passed.");
    else console.log("Dashboard stepper tests passed.");
}).catch((error) => {
    if (typeof print === "function") { print(error.stack); quit(1); }
    else { console.error(error); process.exitCode = 1; }
});
