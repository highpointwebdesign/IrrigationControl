// HydroMesh Irrigation Dashboard JavaScript

"use strict";

const maximumZoneCount = 16;
let zones = [];
const weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
let visibleZoneCount = 0;
let activeZoneId = null;
let zoneEndsAt = 0;
let runQueue = [];
let activeProgram = "";
let activeSource = "";
let activeScheduleId = null;
let apiOnline = null;
let deviceOnline = false;
let isMockDevice = false;
let deviceVersion = null;
let syncStatus = null;
let polling = false;
let statusGeneration = 0;
let savedDeviceAddress = null;
let configurationLoaded = false;
let configurationErrorReported = false;
let defaultScheduleStart = null;
let savingSettings = false;
let editingScheduleId = null;
let deletingSchedule = false;
let duplicatingSchedule = false;
let scheduleZoneOrder = [];
let schedules = [];
const pollingAlertStorageKey = "hydromesh-polling-alert-dismissed";
let pollingAlertsDismissed = false;
let pollingAlertPending = false;
let alertQueue = Promise.resolve();

const iconPaths = {
    drop: '<path d="M12 3s-7 7-7 12a7 7 0 0 0 14 0c0-5-7-12-7-12Z"/><path d="M8 15a4 4 0 0 0 4 4"/>',
    settings: '<path d="m10 2-1 3-2 1-3-.5-2 3.5 2 2v2l-2 2 2 3.5 3-.5 2 1 1 3h4l1-3 2-1 3 .5 2-3.5-2-2v-2l2-2-2-3.5-3 .5-2-1-1-3Z"/><circle cx="12" cy="12" r="3"/>',
    clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    calendar: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M7 3v4m10-4v4M3 11h18m-13 4h2m4 0h2"/>',
    activity: '<path d="M2 12h5l3-8 4 16 3-8h5"/>',
    play: '<path d="m8 4 12 8-12 8Z"/>',
    stop: '<rect x="5" y="5" width="14" height="14" rx="2"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    minus: '<path d="M5 12h14"/>',
    edit: '<path d="m16 3 5 5-12 12-6 1 1-6Z"/><path d="m13 6 5 5"/>',
    copy: '<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/>',
    trash: '<path d="M3 6h18M9 6V3h6v3M5 6l1 15h12l1-15M10 10v7m4-7v7"/>',
    close: '<path d="m6 6 12 12M18 6 6 18"/>',
    up: '<path d="m6 14 6-6 6 6"/>',
    down: '<path d="m6 10 6 6 6-6"/>',
};

const byId = (id) => document.getElementById(id);
const visibleZones = () => zones.slice(0, visibleZoneCount);
const eligibleZones = () => visibleZones().filter((zone) => zone.inService);
const escapeHtml = (value) => String(value).replace(/[&<>"']/g, (character) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
})[character]);

function icon(name) {
    return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${iconPaths[name]}</svg>`;
}

document.querySelectorAll("[data-icon]").forEach((element) => {
    element.innerHTML = icon(element.dataset.icon);
});

function showAlert(options, shouldShow = () => true) {
    const result = alertQueue.then(() => {
        if (!shouldShow()) return {};
        return Swal.fire({ ...options, target: document.querySelector("dialog[open]") || document.body });
    }).catch((error) => {
        console.error("Could not display notification.", error);
        window.alert([options.titleText || options.title, options.text].filter(Boolean).join(" "));
        return {};
    });
    alertQueue = result.then(() => undefined);
    return result;
}

function announce(message) {
    showAlert({ toast: true, position: "top-end", icon: "success", titleText: message,
        showConfirmButton: false, timer: 3000, timerProgressBar: true });
}

function showWarning(message) {
    showAlert({ title: "Unable to run", text: message, icon: "warning" });
}

function reportError(message, error) {
    console.error(message, error);
    const text = `${message}${error?.message ? ` ${error.message}` : ""}`;
    showAlert({ title: "Something went wrong", text, icon: "error" });
}

function reportConfigurationError(error) {
    if (configurationErrorReported) return;
    configurationErrorReported = true;
    reportError("Could not load irrigation configuration.", error);
}

function renderPollingAlertSettings() {
    byId("polling-alert-state").textContent = pollingAlertsDismissed
        ? "Polling alerts are dismissed in this browser until reset."
        : "Polling alerts are enabled in this browser.";
}

function loadPollingAlertPreference() {
    try {
        pollingAlertsDismissed = localStorage.getItem(pollingAlertStorageKey) === "true";
    } catch (error) {
        reportError("Could not read the polling alert preference for this browser.", error);
    }
    renderPollingAlertSettings();
}

function showPollingAlert(kind, error) {
    if (pollingAlertsDismissed || pollingAlertPending) return;
    pollingAlertPending = true;
    const apiFailure = kind === "api-offline";
    showAlert({
        title: apiFailure ? "API offline" : "Device offline",
        text: apiFailure
            ? `The Lucee API is unavailable. Device status is unknown.${error?.message ? ` ${error.message}` : ""}`
            : `${error ? `The Lucee API could not obtain a valid device status. ${error.message} ` : "The Lucee API cannot reach the ESP32. "}The device may still run its previously saved schedule.`,
        icon: "warning",
        confirmButtonText: "Dismiss",
    }, () => !pollingAlertsDismissed && (apiFailure ? apiOnline === false : apiOnline === true && !deviceOnline))
        .then((result) => {
            pollingAlertPending = false;
            if (!result.isConfirmed && !result.isDismissed) return;
            pollingAlertsDismissed = true;
            try {
                localStorage.setItem(pollingAlertStorageKey, "true");
            } catch (storageError) {
                reportError("Polling alert dismissal could not be saved for future visits.", storageError);
            }
            renderPollingAlertSettings();
        });
}

async function api(path, method = "GET", body) {
    const options = { method };
    if (body !== undefined) {
        options.headers = { "Content-Type": "application/json" };
        options.body = JSON.stringify(body);
    }
    const response = await fetch(`/api/${path}`, options);
    const data = await response.json();
    if (!response.ok) {
        const message = data.errors ? Object.values(data.errors).join(" ") : data.error || data.lastError || `HTTP ${response.status}`;
        const error = new Error(message);
        error.status = response.status;
        error.path = path;
        throw error;
    }
    return data;
}

async function loadConfiguration() {
    const [zoneData, scheduleData, preferences] = await Promise.all([
        api("zones"), api("schedules"), api("settings/schedule-preferences"),
    ]);
    defaultScheduleStart = preferences.default_schedule_start;
    visibleZoneCount = zoneData.zone_count;
    zones = zoneData.zones.map((zone) => ({
        ...zone, inService: zone.enabled, duration: zone.default_minutes,
    }));
    schedules = scheduleData.map((schedule) => ({
        ...schedule, time: schedule.start,
        durations: Object.fromEntries(schedule.steps.map((step) => [step.zone, step.minutes])),
        zoneOrder: schedule.steps.map((step) => step.zone),
    }));
    byId("zone-count-description").textContent = visibleZoneCount;
    byId("control-zone-count").textContent = visibleZoneCount;
    renderZones();
    renderSchedules();
    configurationLoaded = true;
}

function updateConnection() {
    const indicator = document.querySelector(".connection");
    const inSync = deviceOnline && syncStatus?.inSync && deviceVersion === syncStatus.schedule_version;
    const state = apiOnline === null ? "checking" : !apiOnline ? "api-offline" : !deviceOnline ? "offline" : inSync ? "synced" : "pending";
    const labels = { checking: "Checking connection", "api-offline": "API offline", offline: "Device offline",
        synced: "Connected - in sync", pending: "Connected - sync pending" };
    if (isMockDevice) {
        labels.offline = "MOCK device offline";
        labels.synced = "MOCK device - in sync";
        labels.pending = "MOCK device - sync pending";
    }
    indicator.dataset.state = state;
    indicator.dataset.mock = isMockDevice ? "true" : "false";
    indicator.lastChild.textContent = ` ${labels[state]}`;
}

async function pollStatus() {
    if (polling) return;
    polling = true;
    const generation = statusGeneration;
    const previousApiOnline = apiOnline;
    const previousDeviceOnline = deviceOnline;
    try {
        const [status, sync] = await Promise.all([api("status"), api("sync-status")]);
        if (generation !== statusGeneration) return;
        const previousActive = activeZoneId;
        const previousOnline = deviceOnline;
        apiOnline = true;
        deviceOnline = status.online === true;
        if (deviceOnline) isMockDevice = status.mock === true;
        deviceVersion = deviceOnline ? status.version : null;
        activeZoneId = deviceOnline ? status.active?.zone ?? null : null;
        activeProgram = deviceOnline ? status.active?.label ?? "" : "";
        activeSource = deviceOnline ? status.active?.source ?? "" : "";
        activeScheduleId = deviceOnline && Number.isInteger(status.active?.schedule_id) ? status.active.schedule_id : null;
        runQueue = deviceOnline ? status.queue.map((step) => step.zone) : [];
        zoneEndsAt = activeZoneId === null ? 0 : Date.now() + status.active.seconds_left * 1000;
        syncStatus = sync;
        if (!configurationLoaded) {
            try {
                await loadConfiguration();
                if (generation !== statusGeneration) return;
                configurationErrorReported = false;
            } catch (error) {
                if (generation !== statusGeneration) return;
                reportConfigurationError(error);
            }
        }
        updateConnection();
        if (previousActive !== activeZoneId || previousOnline !== deviceOnline) renderZones();
        if (previousOnline !== deviceOnline) renderSchedules();
        updateRunningSchedule();
        updateStatus();
        if (!deviceOnline) showPollingAlert("offline");
    } catch (error) {
        const deviceFailure = error.path === "status" && error.status === 502;
        apiOnline = deviceFailure;
        deviceOnline = false;
        deviceVersion = null;
        activeZoneId = null;
        activeSource = "";
        activeScheduleId = null;
        runQueue = [];
        updateConnection();
        renderZones();
        renderSchedules();
        updateStatus();
        if (previousApiOnline !== apiOnline || previousDeviceOnline) console.error("Unable to refresh controller status.", error);
        showPollingAlert(deviceFailure ? "offline" : "api-offline", error);
    } finally {
        polling = false;
        if (generation !== statusGeneration) pollStatus();
    }
}

function reportSync(result) {
    if (result?.sync) syncStatus = result.sync;
    updateConnection();
    if (result?.sync?.ok === false) {
        const text = `Saved locally; device sync failed: ${result.sync.lastError}`;
        showAlert({ title: "Device sync failed", text, icon: "warning" });
    }
}

function showSafetyWarning(warning) {
    if (!warning) return;
    showAlert({ title: "Watering may still be running", text: warning, icon: "warning" });
}

function zoneBody(zone, overrides = {}) {
    return { name: zone.name, enabled: zone.inService, max_minutes: zone.max_minutes,
        default_minutes: zone.duration, ...overrides };
}

async function stopAffectedZones(affected) {
    try {
        const status = await api("status");
        if (!status.online) return "Device offline; the previous run could not be checked or stopped.";
        if (affected(status.active?.zone) || status.queue.some((step) => affected(step.zone))) {
            try {
                await api("stop", "POST");
            } catch (error) {
                return `Stop failed; the change was saved but watering may still be running. ${error.message}`;
            }
        }
    } catch (error) {
        return `Unable to check or stop the device; watering may still be running. ${error.message}`;
    }
    return "";
}

function formatTimer(seconds) {
    const minutes = Math.floor(seconds / 60);
    return `${String(minutes).padStart(2, "0")}:${String(seconds % 60).padStart(2, "0")}`;
}

function updateStatus() {
    const running = activeZoneId !== null;
    byId("active-zone").textContent = running ? activeZoneId : "--";
    byId("active-status").textContent = !deviceOnline ? "offline" : running ? "running" : "idle";
    byId("active-program").textContent = running ? activeProgram : deviceOnline ? "No active program" : "Device status unavailable";
    byId("skip-zone").disabled = !running;
    byId("zone-running-time").textContent = "--";
    const nextZone = zones.find((zone) => zone.id === runQueue[0]);
    byId("next-zone").textContent = nextZone ? `Zone ${nextZone.id}` : "--";
    byId("next-zone-name").textContent = nextZone ? nextZone.name : !deviceOnline ? "Device status unavailable" : running ? "Last zone in this run" : "No zones queued";
    byId("active-count").textContent = `${running ? 1 : 0} active`;
    byId("running-time").textContent = "--";
    document.querySelectorAll("[data-remaining]").forEach((element) => {
        element.textContent = formatTimer(Math.max(0, Math.ceil((zoneEndsAt - Date.now()) / 1000)));
    });
}

async function command(path, body, message) {
    try {
        await api(path, "POST", body);
        announce(message);
        await pollStatus();
    } catch (error) {
        reportError("Device command failed.", error);
    }
}

function renderZones() {
    byId("zone-grid").innerHTML = visibleZones().map((zone) => {
        const active = zone.id === activeZoneId;
        const disabled = !zone.inService;
        return `<article class="zone-card ${active ? "active" : ""} ${!zone.inService ? "out-of-service" : ""}">
            <div class="zone-card-heading">
                <span class="stat-icon blue">${icon("drop")}</span>
                <div><p class="zone-label">Zone ${zone.id}</p><h3>${escapeHtml(zone.name)}</h3></div>
                <button class="icon-button" data-zone-settings="${zone.id}" aria-label="Settings for ${escapeHtml(zone.name)}">${icon("settings")}</button>
            </div>
            <div class="zone-state"><span>${!zone.inService ? "Out of service" : active ? "Running" : "Idle"}</span>${active ? "<span data-remaining></span>" : ""}</div>
            <label class="duration-label" for="duration-${zone.id}">Duration <output id="duration-output-${zone.id}">${zone.duration} min</output></label>
            <input id="duration-${zone.id}" type="range" min="1" max="${zone.max_minutes}" value="${zone.duration}" data-duration="${zone.id}" ${!zone.inService ? "disabled" : ""}>
            <div class="zone-buttons">
                <button class="button ${active ? "danger" : "primary"}" data-toggle-zone="${zone.id}" aria-label="${active ? "Stop" : "Start"} ${escapeHtml(zone.name)}" ${disabled || !deviceOnline ? "disabled" : ""}>${active ? "Stop" : "Start"}</button>
                <button class="button secondary" data-schedule-zone="${zone.id}" ${!zone.inService ? "disabled" : ""}>Schedule</button>
            </div>
        </article>`;
    }).join("");
    byId("run-all").disabled = !deviceOnline || eligibleZones().length === 0;
    updateStatus();
}

function renderSchedules() {
    byId("schedule-list").innerHTML = schedules.length ? schedules.map((schedule) => {
        const duration = Object.values(schedule.durations).reduce((total, minutes) => total + minutes, 0);
        const days = schedule.days.length === 7 ? "Daily" : schedule.days.length ? schedule.days.map((day) => weekdays[day]).join(", ") : "No days selected - edit required";
        const name = escapeHtml(schedule.name);
        const available = schedule.zoneOrder.some((id) => id <= visibleZoneCount && zones.find((zone) => zone.id === id)?.inService);
        return `<article class="schedule-row" data-schedule-id="${schedule.id}">
            <span class="stat-icon blue">${icon("calendar")}</span>
            <div class="schedule-info"><h3>${name}</h3><div class="schedule-details">
                <span>${icon("clock")} ${escapeHtml(schedule.time)}</span><span>${icon("calendar")} ${days}</span>
                <span>${duration}m &middot; ${Object.keys(schedule.durations).length} zones</span>
            </div><p class="schedule-zone-order">Run order: ${schedule.zoneOrder.map((id) => `Zone ${id}`).join(" &rarr; ")}</p>
            ${schedule.enabled && !available ? '<p>No available zones; schedule will resume when a zone returns to service.</p>' : ""}</div>
            <div class="schedule-actions">
                <button class="icon-button" data-run-schedule="${schedule.id}" aria-label="Run now: ${name}" title="Run now" ${!deviceOnline ? "disabled" : ""}>${icon("play")}</button>
                <button class="icon-button" data-edit-schedule="${schedule.id}" aria-label="Edit ${name}" title="Edit schedule">${icon("edit")}</button>
                <button class="icon-button" data-duplicate-schedule="${schedule.id}" aria-label="Duplicate ${name}" title="Duplicate schedule">${icon("copy")}</button>
                <button class="icon-button" data-delete-schedule="${schedule.id}" aria-label="Delete ${name}" title="Delete schedule">${icon("trash")}</button>
                <input type="checkbox" class="switch" data-enable-schedule="${schedule.id}" aria-label="Enable ${name}" ${schedule.enabled ? "checked" : ""}>
            </div>
        </article>`;
    }).join("") : '<p class="empty-state">No schedules yet. Add one to plan your watering.</p>';
    updateRunningSchedule();
}

function updateRunningSchedule() {
    let runningId = deviceOnline && activeZoneId !== null ? activeScheduleId : null;
    if (runningId === null && deviceOnline && activeZoneId !== null && activeSource === "schedule") {
        const matches = schedules.filter((schedule) => schedule.name === activeProgram);
        if (matches.length === 1) runningId = matches[0].id;
    }
    document.querySelectorAll(".schedule-row[data-schedule-id]").forEach((row) => {
        const running = Number(row.dataset.scheduleId) === runningId;
        row.classList.toggle("is-running", running);
        const name = row.querySelector("h3").textContent;
        row.setAttribute("aria-label", running ? `${name} - running` : name);
        const button = row.querySelector("[data-run-schedule]");
        button.innerHTML = icon(running ? "stop" : "play");
        button.setAttribute("aria-label", running ? `Stop all zones: ${name}` : `Run now: ${name}`);
        button.title = running ? "Stop all zones" : "Run now";
    });
}

function selectTab(tabName) {
    ["schedule", "manual"].forEach((name) => {
        const selected = name === tabName;
        byId(`${name}-tab`).setAttribute("aria-selected", String(selected));
        byId(`${name}-tab`).tabIndex = selected ? 0 : -1;
        byId(`${name}-panel`).hidden = !selected;
    });
}

document.querySelector('[role="tablist"]').addEventListener("click", (event) => {
    const tab = event.target.closest('[role="tab"]');
    if (tab) selectTab(tab.id.split("-")[0]);
});
document.querySelector('[role="tablist"]').addEventListener("keydown", (event) => {
    if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return;
    event.preventDefault();
    const tabName = event.key === "Home" ? "schedule" : event.key === "End" ? "manual" : byId("manual-panel").hidden ? "manual" : "schedule";
    selectTab(tabName);
    byId(`${tabName}-tab`).focus();
});

byId("run-all").addEventListener("click", async () => {
    const available = eligibleZones();
    if (!available.length) return;
    await command("run", { source: "run_all", steps: available.map((zone) => ({ zone: zone.id, minutes: zone.duration })) }, "Run All sent to the device.");
});
document.querySelectorAll("[data-stop-all]").forEach((button) => {
    button.addEventListener("click", () => command("stop", undefined, "Stop sent to the device."));
});
byId("skip-zone").addEventListener("click", () => command("skip", undefined, "Skip sent to the device."));

byId("zone-grid").addEventListener("click", async (event) => {
    const toggle = event.target.closest("[data-toggle-zone]");
    const schedule = event.target.closest("[data-schedule-zone]");
    const settings = event.target.closest("[data-zone-settings]");
    if (toggle) {
        const zone = zones.find((entry) => entry.id === Number(toggle.dataset.toggleZone));
        if (zone.id === activeZoneId) await command("stop", undefined, "Stop sent to the device.");
        else if (zone.inService) {
            await command("run", { source: "manual", steps: [{ zone: zone.id, minutes: zone.duration }] }, `${zone.name} run sent to the device.`);
        }
    }
    if (schedule) openScheduleEditor(null, Number(schedule.dataset.scheduleZone));
    if (settings) {
        openSettings();
        byId(`zone-name-${settings.dataset.zoneSettings}`).focus();
    }
});
byId("zone-grid").addEventListener("input", (event) => {
    if (!event.target.matches("[data-duration]")) return;
    const zone = zones.find((entry) => entry.id === Number(event.target.dataset.duration));
    byId(`duration-output-${zone.id}`).textContent = `${event.target.value} min`;
});
byId("zone-grid").addEventListener("change", async (event) => {
    if (!event.target.matches("[data-duration]")) return;
    const zone = zones.find((entry) => entry.id === Number(event.target.dataset.duration));
    try {
        const result = await api(`zones/${zone.id}`, "PUT", zoneBody(zone, { default_minutes: Number(event.target.value) }));
        zone.duration = Number(event.target.value);
        reportSync(result);
    } catch (error) {
        event.target.value = zone.duration;
        byId(`duration-output-${zone.id}`).textContent = `${zone.duration} min`;
        reportError("Could not save manual duration.", error);
    }
});

function openScheduleEditor(schedule = null, preselectedZoneId = null) {
    if (!schedule && defaultScheduleStart === null) {
        reportError("Could not open a new schedule.", new Error("Schedule settings have not loaded."));
        return;
    }
    editingScheduleId = schedule?.id ?? null;
    byId("schedule-dialog-title").textContent = schedule ? "Edit Schedule" : "New Schedule";
    byId("schedule-name").value = schedule?.name ?? "";
    byId("schedule-time").value = schedule?.time ?? defaultScheduleStart;
    byId("schedule-error").textContent = "";
    byId("day-picker").innerHTML = weekdays.map((day, index) =>
        `<label class="day-choice"><input type="checkbox" name="day" value="${index}" ${schedule?.days.includes(index) ? "checked" : ""}>${day}</label>`
    ).join("");
    byId("schedule-zone-picker").innerHTML = visibleZones().map((zone) => {
        const selected = schedule ? Object.hasOwn(schedule.durations, zone.id) : zone.inService && zone.id === preselectedZoneId;
        const duration = schedule?.durations[zone.id] ?? zone.duration;
        return `<div class="zone-card ${selected ? "selected" : ""} ${!zone.inService ? "out-of-service" : ""}">
            <div class="zone-card-heading">
                <span class="stat-icon blue">${icon("drop")}</span>
                <div><p class="zone-label">Zone ${zone.id}</p><h3>${escapeHtml(zone.name)}</h3></div>
                <input type="checkbox" class="switch" name="zone" value="${zone.id}" ${selected ? "checked" : ""} ${!zone.inService && !selected ? "disabled" : ""} aria-label="Include zone ${zone.id}: ${escapeHtml(zone.name)}">
            </div>
            <div class="zone-state">${zone.inService ? "Available" : "Out of service"}</div>
            <label class="duration-label" for="schedule-duration-${zone.id}">Duration <output id="schedule-duration-output-${zone.id}" for="schedule-duration-${zone.id}">${duration} min</output></label>
            <input id="schedule-duration-${zone.id}" type="range" min="1" max="${zone.max_minutes}" step="1" value="${duration}" ${selected && zone.inService ? "" : "disabled"}>
        </div>`;
    }).join("");
    // Keep stored hidden/out-of-service zones unless explicitly removed by the user.
    scheduleZoneOrder = schedule ? [...schedule.zoneOrder] : preselectedZoneId ? [preselectedZoneId] : [];
    renderScheduleOrder();
    updateScheduleSummary();
    byId("schedule-dialog").showModal();
}

function updateScheduleSummary() {
    const total = scheduleZoneOrder.reduce((sum, id) => sum + scheduleDuration(id), 0);
    byId("schedule-summary").textContent = `${scheduleZoneOrder.length} selected / ${total} min total`;
}

function scheduleDuration(id) {
    const input = byId(`schedule-duration-${id}`);
    return input ? Number(input.value) : schedules.find((schedule) => schedule.id === editingScheduleId).durations[id];
}

function renderScheduleOrder({ animate = false } = {}) {
    const list = byId("schedule-run-order");
    const previousPositions = new Map();
    if (animate && !window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
        for (const item of list.querySelectorAll("[data-run-order-zone]")) {
            previousPositions.set(Number(item.dataset.runOrderZone), item.getBoundingClientRect().top);
        }
    }

    list.innerHTML = scheduleZoneOrder.map((id, index) => {
        const zone = zones[id - 1];
        const unavailable = id > visibleZoneCount ? " (hidden)" : !zone.inService ? " (out of service)" : "";
        return `<li data-run-order-zone="${id}"><span class="muted">${index + 1}.</span><span class="run-order-name">Zone ${id}: ${escapeHtml(zone.name)}${unavailable}</span>
            <button type="button" class="icon-button" data-move-zone="${id}" data-direction="-1" aria-label="Move zone ${id} up" ${index === 0 ? "disabled" : ""}>${icon("up")}</button>
            <button type="button" class="icon-button" data-move-zone="${id}" data-direction="1" aria-label="Move zone ${id} down" ${index === scheduleZoneOrder.length - 1 ? "disabled" : ""}>${icon("down")}</button>
            <button type="button" class="icon-button" data-remove-ordered-zone="${id}" aria-label="Remove zone ${id} from schedule">${icon("close")}</button>
        </li>`;
    }).join("");

    for (const item of list.querySelectorAll("[data-run-order-zone]")) {
        const previousTop = previousPositions.get(Number(item.dataset.runOrderZone));
        if (previousTop === undefined || typeof item.animate !== "function") continue;
        const offset = previousTop - item.getBoundingClientRect().top;
        if (Math.abs(offset) < 1) continue;
        item.animate(
            [{ transform: `translateY(${offset}px)` }, { transform: "translateY(0)" }],
            { duration: 220, easing: "ease-out" }
        );
    }
}

byId("schedule-run-order").addEventListener("click", (event) => {
    const move = event.target.closest("[data-move-zone]");
    const remove = event.target.closest("[data-remove-ordered-zone]");
    if (move) {
        const id = Number(move.dataset.moveZone);
        const index = scheduleZoneOrder.indexOf(id);
        const destination = index + Number(move.dataset.direction);
        if (destination < 0 || destination >= scheduleZoneOrder.length) return;
        [scheduleZoneOrder[index], scheduleZoneOrder[destination]] = [scheduleZoneOrder[destination], scheduleZoneOrder[index]];
        renderScheduleOrder({ animate: true });
        const button = byId("schedule-run-order").querySelector(`[data-move-zone="${id}"][data-direction="${move.dataset.direction}"]`);
        if (!button.disabled) button.focus();
        else button.parentElement.querySelector("[data-remove-ordered-zone]").focus();
    }
    if (remove) {
        const id = Number(remove.dataset.removeOrderedZone);
        scheduleZoneOrder = scheduleZoneOrder.filter((zoneId) => zoneId !== id);
        const checkbox = byId("schedule-zone-picker").querySelector(`input[name="zone"][value="${id}"]`);
        if (checkbox) {
            checkbox.checked = false;
            checkbox.dispatchEvent(new Event("change", { bubbles: true }));
            checkbox.focus();
        } else {
            renderScheduleOrder();
            updateScheduleSummary();
            byId("schedule-name").focus();
        }
    }
});

byId("new-schedule").addEventListener("click", () => openScheduleEditor());
byId("schedule-zone-picker").addEventListener("change", (event) => {
    if (event.target.name === "zone") {
        const id = Number(event.target.value);
        const durationInput = byId(`schedule-duration-${id}`);
        durationInput.disabled = !event.target.checked || !zones[id - 1].inService;
        event.target.closest(".zone-card").classList.toggle("selected", event.target.checked);
        event.target.disabled = !zones[id - 1].inService && !event.target.checked;
        scheduleZoneOrder = scheduleZoneOrder.filter((zoneId) => zoneId !== id);
        if (event.target.checked) scheduleZoneOrder.push(id);
        renderScheduleOrder();
    }
    updateScheduleSummary();
});
byId("schedule-zone-picker").addEventListener("input", (event) => {
    if (event.target.type === "range") {
        byId(event.target.id.replace("schedule-duration-", "schedule-duration-output-")).textContent = `${event.target.value} min`;
    }
    updateScheduleSummary();
});
byId("schedule-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const days = [...byId("day-picker").querySelectorAll("input:checked")].map((input) => Number(input.value));
    if (!days.length) {
        byId("schedule-error").textContent = "Select at least one day before saving the schedule.";
        byId("day-picker").querySelector("input").focus();
        return;
    }
    if (!scheduleZoneOrder.length || !byId("schedule-name").value.trim()) {
        byId("schedule-error").textContent = "Enter a schedule name and select at least one zone.";
        return;
    }
    const previous = schedules.find((schedule) => schedule.id === editingScheduleId);
    const schedule = {
        name: byId("schedule-name").value.trim(),
        start: byId("schedule-time").value,
        days,
        steps: scheduleZoneOrder.map((zone) => ({ zone, minutes: scheduleDuration(zone) })),
        enabled: previous?.enabled ?? true,
    };
    const submit = byId("schedule-form").querySelector('[type="submit"]');
    submit.disabled = true;
    try {
        const result = await api(previous ? `schedules/${previous.id}` : "schedules", previous ? "PUT" : "POST", schedule);
        await loadConfiguration();
        reportSync(result);
        byId("schedule-dialog").close();
        if (result.sync?.ok !== false) announce(`${schedule.name} saved.`);
    } catch (error) {
        if (error.status === 422) byId("schedule-error").textContent = error.message;
        else reportError("Could not save schedule.", error);
    } finally {
        submit.disabled = false;
    }
});
byId("schedule-list").addEventListener("click", async (event) => {
    const run = event.target.closest("[data-run-schedule]");
    if (run) {
        if (run.closest(".schedule-row").classList.contains("is-running")) {
            await command("stop", undefined, "Stop sent to the device.");
            return;
        }
        const schedule = schedules.find((entry) => entry.id === Number(run.dataset.runSchedule));
        if (!schedule.days.length) {
            showWarning("Select at least one day in the schedule editor before running this schedule.");
            return;
        }
        const available = schedule.zoneOrder.filter((id) => id <= visibleZoneCount && zones[id - 1].inService);
        if (!available.length) {
            showWarning(`${schedule.name} cannot run: no scheduled zones are currently in service and visible.`);
            return;
        }
        await command("run", { source: "manual", schedule_id: schedule.id, steps: available.map((zone) => ({ zone, minutes: schedule.durations[zone] })) },
            `${schedule.name} sent to the device. ${schedule.zoneOrder.length - available.length} unavailable zones skipped.`);
        return;
    }
    const edit = event.target.closest("[data-edit-schedule]");
    const duplicate = event.target.closest("[data-duplicate-schedule]");
    const remove = event.target.closest("[data-delete-schedule]");
    if (edit) openScheduleEditor(schedules.find((schedule) => schedule.id === Number(edit.dataset.editSchedule)));
    if (duplicate) {
        if (duplicatingSchedule) return;
        const source = schedules.find((schedule) => schedule.id === Number(duplicate.dataset.duplicateSchedule));
        const copy = {
            name: `${source.name} COPY`, start: source.start, days: [...source.days],
            steps: source.steps.map((step) => ({ zone: step.zone, minutes: step.minutes })), enabled: false,
        };
        duplicatingSchedule = true;
        duplicate.disabled = true;
        try {
            const result = await api("schedules", "POST", copy);
            await loadConfiguration();
            reportSync(result);
            byId("schedule-list").querySelector(`[data-edit-schedule="${result.schedule.id}"]`)?.focus();
            if (result.sync?.ok !== false) announce(`${copy.name} created and disabled.`);
        } catch (error) {
            reportError("Could not duplicate schedule.", error);
        } finally {
            duplicatingSchedule = false;
            duplicate.disabled = false;
        }
        return;
    }
    if (remove) {
        if (deletingSchedule) return;
        const id = Number(remove.dataset.deleteSchedule);
        const schedule = schedules.find((entry) => entry.id === id);
        deletingSchedule = true;
        try {
            const confirmation = await showAlert({
                title: "Delete schedule?",
                text: `Permanently delete "${schedule.name}"? Its zone run order will also be removed. This cannot be undone.`,
                icon: "warning", showCancelButton: true, confirmButtonText: "Delete schedule",
                cancelButtonText: "Cancel", confirmButtonColor: "#b73843", focusCancel: true,
            });
            if (!confirmation.isConfirmed) return;
            const result = await api(`schedules/${id}`, "DELETE");
            await loadConfiguration();
            reportSync(result);
            byId("new-schedule").focus();
            if (result.sync?.ok !== false) announce("Schedule deleted.");
        } catch (error) {
            reportError("Could not delete schedule.", error);
        } finally {
            deletingSchedule = false;
        }
    }
});
byId("schedule-list").addEventListener("change", async (event) => {
    if (!event.target.matches("[data-enable-schedule]")) return;
    const schedule = schedules.find((entry) => entry.id === Number(event.target.dataset.enableSchedule));
    const enabled = event.target.checked;
    event.target.disabled = true;
    try {
        const result = await api(`schedules/${schedule.id}/enable`, "POST", { enabled });
        schedule.enabled = enabled;
        reportSync(result);
        if (result.sync?.ok !== false) announce(`${schedule.name} ${enabled ? "enabled" : "disabled"}.`);
    } catch (error) {
        event.target.checked = schedule.enabled;
        reportError("Could not change schedule.", error);
    } finally {
        event.target.disabled = false;
    }
});

function renderSettings() {
    byId("zone-count").value = visibleZoneCount;
    byId("remove-zone").disabled = savingSettings || visibleZoneCount <= 1;
    byId("add-zone").disabled = savingSettings || visibleZoneCount >= zones.length;
    byId("zone-count").disabled = savingSettings;
    renderSettingsZones();
}

function renderSettingsZones() {
    byId("settings-zone-list").innerHTML = visibleZones().map((zone) =>
        `<div class="settings-row">
            <label for="zone-name-${zone.id}">Zone ${zone.id}</label>
            <input id="zone-name-${zone.id}" data-zone-name="${zone.id}" placeholder="${escapeHtml(zone.name)}" maxlength="60" aria-label="Zone ${zone.id} name">
            <button class="service-button" data-zone-service="${zone.id}" aria-pressed="${zone.inService}" aria-label="Zone ${zone.id} in service">${zone.inService ? "In service" : "Out of service"}</button>
        </div>`
    ).join("");
}

async function loadDefaultMinutes() {
    const input = byId("default-minutes");
    const save = byId("save-default-minutes");
    input.disabled = save.disabled = true;
    byId("default-minutes-error").textContent = "";
    try {
        const result = await api("settings/default-minutes");
        input.value = result.default_minutes;
        input.disabled = save.disabled = false;
    } catch (error) {
        reportError("Could not load the default zone duration.", error);
    }
}

async function loadMaximumMinutes() {
    const input = byId("maximum-minutes");
    const save = byId("save-maximum-minutes");
    input.disabled = save.disabled = true;
    byId("maximum-minutes-error").textContent = "";
    try {
        const result = await api("settings/maximum-minutes");
        input.value = result.maximum_minutes;
        input.disabled = save.disabled = false;
    } catch (error) {
        reportError("Could not load the maximum zone duration.", error);
    }
}

async function loadSchedulePreferences() {
    const timezone = byId("timezone");
    const start = byId("default-schedule-start");
    const save = byId("save-schedule-preferences");
    timezone.disabled = start.disabled = save.disabled = true;
    byId("schedule-preferences-error").textContent = "";
    try {
        const result = await api("settings/schedule-preferences");
        timezone.replaceChildren(...result.timezones.map((zone) => new Option(zone.label, zone.value)));
        timezone.value = result.timezone;
        if (timezone.selectedIndex < 0) throw new Error("The saved time zone is not supported.");
        start.value = result.default_schedule_start;
        defaultScheduleStart = result.default_schedule_start;
        timezone.disabled = start.disabled = save.disabled = false;
    } catch (error) {
        reportError("Could not load schedule settings.", error);
    }
}

async function openSettings() {
    renderSettings();
    const input = byId("device-address");
    const save = byId("save-device-address");
    const sync = byId("sync-device");
    savedDeviceAddress = null;
    input.value = "";
    input.disabled = save.disabled = sync.disabled = true;
    byId("device-address-error").textContent = "";
    byId("settings-dialog").showModal();
    loadDefaultMinutes();
    loadMaximumMinutes();
    loadSchedulePreferences();
    try {
        const result = await api("settings/device-url");
        savedDeviceAddress = result.device_url;
        input.value = savedDeviceAddress;
        input.disabled = save.disabled = sync.disabled = false;
    } catch (error) {
        reportError("Could not load controller address.", error);
    }
}

byId("open-settings").addEventListener("click", openSettings);
byId("schedule-preferences-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const timezone = byId("timezone");
    const start = byId("default-schedule-start");
    const save = byId("save-schedule-preferences");
    const errorField = byId("schedule-preferences-error");
    errorField.textContent = "";
    timezone.disabled = start.disabled = save.disabled = true;
    try {
        const result = await api("settings/schedule-preferences", "PUT", {
            timezone: timezone.value, default_schedule_start: start.value,
        });
        defaultScheduleStart = result.default_schedule_start;
        reportSync(result);
        if (result.sync?.ok !== false) announce("Schedule settings saved.");
        await pollStatus();
    } catch (error) {
        if (error.status === 422) errorField.textContent = error.message;
        else reportError("Could not save schedule settings.", error);
    } finally {
        timezone.disabled = start.disabled = save.disabled = false;
    }
});
byId("maximum-minutes-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const input = byId("maximum-minutes");
    const save = byId("save-maximum-minutes");
    const errorField = byId("maximum-minutes-error");
    errorField.textContent = "";
    input.disabled = save.disabled = true;
    try {
        const result = await api("settings/maximum-minutes", "PUT", { maximum_minutes: Number(input.value) });
        input.value = result.maximum_minutes;
        try {
            await loadConfiguration();
            await loadDefaultMinutes();
        } catch (error) {
            reportError("Maximum saved, but the dashboard could not refresh.", error);
        }
        reportSync(result);
        if (result.adjusted_schedules) {
            showAlert({ title: "Scheduled durations shortened",
                text: `${result.adjusted_schedules} schedule(s) contained durations above the new maximum.`, icon: "warning" });
        } else if (result.sync?.ok !== false) {
            announce("Maximum duration applied to all zones.");
        }
        await pollStatus();
    } catch (error) {
        if (error.status === 422) errorField.textContent = error.message;
        else reportError("Could not save the maximum zone duration.", error);
    } finally {
        input.disabled = save.disabled = false;
    }
});
byId("default-minutes-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const input = byId("default-minutes");
    const save = byId("save-default-minutes");
    const errorField = byId("default-minutes-error");
    errorField.textContent = "";
    input.disabled = save.disabled = true;
    try {
        const result = await api("settings/default-minutes", "PUT", { default_minutes: Number(input.value) });
        input.value = result.default_minutes;
        zones = result.zones.map((zone) => ({
            ...zone, inService: zone.enabled, duration: zone.default_minutes,
        }));
        renderZones();
        if (result.limited_zone_count) {
            const text = `Saved. ${result.limited_zone_count} zone(s) were limited to their maximum duration.`;
            showAlert({ title: "Some durations were limited", text, icon: "warning" });
        } else {
            announce("Default duration applied to all zones.");
        }
    } catch (error) {
        if (error.status === 422) errorField.textContent = error.message;
        else reportError("Could not save the default zone duration.", error);
    } finally {
        input.disabled = save.disabled = false;
    }
});
byId("device-address-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const input = byId("device-address");
    const save = byId("save-device-address");
    const sync = byId("sync-device");
    const errorField = byId("device-address-error");
    errorField.textContent = "";
    input.disabled = save.disabled = sync.disabled = true;
    try {
        const result = await api("settings/device-url", "PUT", { device_url: input.value });
        savedDeviceAddress = result.device_url;
        input.value = savedDeviceAddress;
        if (result.changed) {
            statusGeneration++;
            syncStatus = result.sync;
            apiOnline = null;
            deviceOnline = false;
            isMockDevice = false;
            deviceVersion = null;
            activeZoneId = null;
            activeProgram = "";
            activeSource = "";
            activeScheduleId = null;
            runQueue = [];
            zoneEndsAt = 0;
            updateConnection();
            renderZones();
            renderSchedules();
            updateStatus();
            announce("Controller address saved. Sync the schedule when ready.");
            await pollStatus();
        } else {
            announce("Controller address unchanged.");
        }
    } catch (error) {
        if (error.status === 422) errorField.textContent = error.message;
        else reportError("Could not save controller address.", error);
    } finally {
        input.disabled = save.disabled = sync.disabled = false;
    }
});
byId("sync-device").addEventListener("click", async () => {
    const input = byId("device-address");
    const button = byId("sync-device");
    if (input.value.trim() !== savedDeviceAddress) {
        byId("device-address-error").textContent = "Save the address before syncing.";
        return;
    }
    const confirmation = await showAlert({
        title: "Sync schedule?",
        text: "This replaces the schedule stored on the controller at the saved address.",
        icon: "question", showCancelButton: true, confirmButtonText: "Sync schedule",
    });
    if (!confirmation.isConfirmed) return;
    input.disabled = byId("save-device-address").disabled = button.disabled = true;
    try {
        syncStatus = await api("sync", "POST");
        announce("Schedule synced to the controller.");
    } catch (error) {
        reportError("Could not sync the schedule to the controller.", error);
    } finally {
        input.disabled = byId("save-device-address").disabled = button.disabled = false;
        await pollStatus();
    }
});
async function changeZoneCount(count) {
    if (savingSettings || count === visibleZoneCount) return;
    savingSettings = true;
    renderSettings();
    try {
        const warning = count < visibleZoneCount ? await stopAffectedZones((id) => id != null && id > count) : "";
        const result = await api("settings/zone-count", "PUT", { zone_count: count });
        await loadConfiguration();
        reportSync(result);
        showSafetyWarning(warning);
        if (!warning && result.sync?.ok !== false) announce("Zone count saved.");
        await pollStatus();
    } catch (error) {
        reportError("Could not save zone count.", error);
    } finally {
        savingSettings = false;
        renderSettings();
    }
}
byId("remove-zone").addEventListener("click", () => changeZoneCount(Math.max(1, visibleZoneCount - 1)));
byId("add-zone").addEventListener("click", () => changeZoneCount(Math.min(maximumZoneCount, visibleZoneCount + 1)));
byId("zone-count").addEventListener("change", (event) => {
    if (!event.target.validity.valid || event.target.value === "") {
        event.target.reportValidity();
        event.target.value = visibleZoneCount;
    } else changeZoneCount(Number(event.target.value));
});
byId("settings-zone-list").addEventListener("change", async (event) => {
    if (!event.target.matches("[data-zone-name]")) return;
    const zone = zones.find((entry) => entry.id === Number(event.target.dataset.zoneName));
    const name = event.target.value.trim();
    if (!name || name === zone.name) {
        event.target.value = "";
        return;
    }
    try {
        const result = await api(`zones/${zone.id}`, "PUT", zoneBody(zone, { name }));
        zone.name = name;
        event.target.value = "";
        event.target.placeholder = name;
        renderZones();
        reportSync(result);
    } catch (error) {
        reportError("Could not save zone name.", error);
    }
});
byId("settings-zone-list").addEventListener("click", async (event) => {
    const button = event.target.closest("[data-zone-service]");
    if (!button || savingSettings) return;
    const zone = zones.find((entry) => entry.id === Number(button.dataset.zoneService));
    const enabled = !zone.inService;
    savingSettings = true;
    button.disabled = true;
    try {
        const warning = !enabled ? await stopAffectedZones((id) => id === zone.id) : "";
        const result = await api(`zones/${zone.id}`, "PUT", zoneBody(zone, { enabled }));
        await loadConfiguration();
        reportSync(result);
        showSafetyWarning(warning);
        if (!warning && result.sync?.ok !== false) announce(`${zone.name} ${enabled ? "in service" : "out of service"}.`);
        await pollStatus();
    } catch (error) {
        reportError("Could not change zone service status.", error);
    } finally {
        savingSettings = false;
        renderSettings();
        byId("settings-zone-list").querySelector(`[data-zone-service="${zone.id}"]`)?.focus();
    }
});

document.querySelectorAll("[data-close-dialog]").forEach((button) => {
    button.addEventListener("click", () => button.closest("dialog").close());
});

byId("reset-polling-alerts").addEventListener("click", () => {
    try {
        localStorage.removeItem(pollingAlertStorageKey);
        pollingAlertsDismissed = false;
        renderPollingAlertSettings();
        announce("Polling alerts reset for this browser.");
        pollStatus();
    } catch (error) {
        reportError("Could not reset polling alerts for this browser.", error);
    }
});
window.addEventListener("storage", (event) => {
    if (event.key !== pollingAlertStorageKey) return;
    pollingAlertsDismissed = event.newValue === "true";
    renderPollingAlertSettings();
});

byId("zone-count").max = maximumZoneCount;
loadPollingAlertPreference();
updateConnection();
renderZones();
renderSchedules();
async function initializeDashboard() {
    try {
        await loadConfiguration();
    } catch (error) {
        console.error("Could not load irrigation configuration.", error);
        await pollStatus();
        if (apiOnline && !configurationLoaded) reportConfigurationError(error);
        return;
    }
    await pollStatus();
}
initializeDashboard();
setInterval(pollStatus, 2500);
setInterval(updateStatus, 1000);
