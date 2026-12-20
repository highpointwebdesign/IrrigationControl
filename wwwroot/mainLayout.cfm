<cfsetting showdebugoutput="false" />
<cfswitch expression="#thisTag.ExecutionMode#">
	<cfcase value="start">
		<cfif (structKeyExists(request, "supressLayout") && request.supressLayout EQ true) or (structKeyExists(url, "supressLayout") && url.supressLayout EQ true)>
		<cfelse>
			<!DOCTYPE html>
			<html>
				<head>
					<meta charset="utf-8">
					<meta name="viewport" content="width=device-width, initial-scale=1">
					<meta name="theme-color" content="#168ce8">
					<title>HydroMesh | Irrigation Dashboard</title>
					<link rel="icon" href="data:,">
					<link rel="stylesheet" href="./assets/dashboard.css?v=8">
					<script src="./assets/js/vendor/sweetalert2/sweetalert2.all.min.js" defer></script>
					<!--- <script src="./assets/dashboard.js?v=16" defer></script> --->

					<cfset passwordResetVersion = hash(fileRead(expandPath("/assets/dashboard.js")), "SHA-256")>
					<cfoutput><script src="/assets/dashboard.js?ver=#passwordResetVersion#" defer></script></cfoutput>


					<meta name="viewport" content="initial-scale=1, maximum-scale=10, minimum-scale=1, user-scalable=yes">
				</head>
				<body>
					<header class="site-header">
						<div class="container header-content">
							<a class="brand" href="./" aria-label="HydroMesh home">
								<span class="brand-icon" data-icon="drop"></span>
								<span><strong>Hydro<span>Mesh</span></strong><small>ESP32 Irrigation Controller</small></span>
							</a>
							<div class="header-actions">
								<button class="icon-button" id="open-settings" aria-label="System settings"
									title="System settings"><span data-icon="settings"></span></button>
								<span class="connection"><span class="status-dot"></span> Connected</span>
							</div>
						</div>
					</header>

					<main class="container">
						<!--- <p id="storage-error" class="error" role="alert"></p> --->
		</cfif>
	</cfcase>

	<cfcase value="end">
		<cfif (structKeyExists(request, "supressLayout") && request.supressLayout EQ true) or (structKeyExists(url, "supressLayout") && url.supressLayout EQ true)>

		<cfelse>
					<!--- <p id="announcement" class="announcement" role="status"></p> --->
					<cfoutput>
						<footer>HydroMesh &bull;
							Version: #server.lucee.version# &bull; <a href="javascript:" target="_blank"><span class="icon-ico_help_rnd_lg">Help</span></a>
						</footer>
					</cfoutput>
				</main>

				<dialog id="schedule-dialog" aria-labelledby="schedule-dialog-title">
					<form id="schedule-form">
						<div class="dialog-heading">
							<div>
								<h2 id="schedule-dialog-title">New Schedule</h2>
								<p>Name the program, choose a start time and frequency, then pick zones and their run times.</p>
							</div>
							<button type="button" class="icon-button" data-close-dialog aria-label="Close schedule editor"><span
									data-icon="close"></span></button>
						</div>
						<label class="field">Schedule name<input id="schedule-name" name="name" placeholder="e.g. Morning Watering"
								maxlength="80" required></label>
						<div class="schedule-options">
							<label class="field">Start time<input id="schedule-time" name="time" type="time" value="06:00"
									required></label>
							<fieldset>
								<legend>Frequency <span class="muted">(select at least one day)</span></legend>
								<div id="day-picker" class="day-picker"></div>
							</fieldset>
						</div>
						<div class="section-heading">
							<h3>Zones &amp; duration</h3><span id="schedule-summary" class="muted"></span>
						</div>
						<div id="schedule-zone-picker" class="schedule-zone-grid"></div>
						<section class="run-order-section" aria-labelledby="run-order-title">
							<h3 id="run-order-title">Zone run order</h3>
							<p>Zones run from top to bottom. Use the arrows to change the order for this schedule.</p>
							<ol id="schedule-run-order" class="run-order-list"></ol>
						</section>
						<p id="schedule-error" class="error" role="alert"></p>
						<div class="dialog-footer">
							<button type="button" class="button outline" data-close-dialog>Cancel</button>
							<button class="button primary" type="submit">Save Schedule</button>
						</div>
					</form>
				</dialog>

				<dialog id="settings-dialog" aria-labelledby="settings-title">
					<div class="dialog-heading">
						<div>
							<h2 id="settings-title">System Settings</h2>
							<p>Configure the controller and manage your zones.</p>
						</div>
						<button class="icon-button" data-close-dialog aria-label="Close system settings"><span
								data-icon="close"></span></button>
					</div>
					<form id="device-address-form" class="device-address-setting">
						<label class="field" for="device-address">Controller address</label>
						<p>Enter the ESP32 IP address or hostname, with an optional port.</p>
						<div class="device-address-controls">
							<input id="device-address" name="device_url" type="text" placeholder="http://192.168.1.50" autocomplete="off" required disabled aria-describedby="device-address-error">
							<button id="save-device-address" class="button secondary" type="submit" disabled>Save address</button>
						</div>
						<p id="device-address-error" class="error" role="alert"></p>
						<p>Changing the address does not send the schedule. Schedule and zone changes still sync automatically.</p>
						<button id="sync-device" class="button secondary small" type="button" disabled>Sync schedule to controller</button>
					</form>
					<form id="schedule-preferences-form" class="default-minutes-setting">
						<label class="field" for="timezone">Time zone
							<select id="timezone" required disabled></select>
						</label>
						<label class="field preference-start" for="default-schedule-start">Default schedule start
							<input id="default-schedule-start" type="time" required disabled>
						</label>
						<p>Time zone changes are sent to the controller. The default start applies to new schedules only.</p>
						<p id="schedule-preferences-error" class="error" role="alert"></p>
						<button id="save-schedule-preferences" class="button secondary" type="submit" disabled>Save schedule settings</button>
					</form>
					<form id="maximum-minutes-form" class="default-minutes-setting">
						<label class="field" for="maximum-minutes">Maximum zone duration (minutes)</label>
						<p>Applies to all zones. Longer saved manual and schedule durations are shortened; an active run is not stopped.</p>
						<div class="default-minutes-controls">
							<input id="maximum-minutes" type="number" min="1" max="2147483647" step="1" required disabled aria-describedby="maximum-minutes-error">
							<button id="save-maximum-minutes" class="button secondary" type="submit" disabled>Apply maximum</button>
						</div>
						<p id="maximum-minutes-error" class="error" role="alert"></p>
					</form>
					<form id="default-minutes-form" class="default-minutes-setting">
						<label class="field" for="default-minutes">Default zone duration (minutes)</label>
						<p>Saving applies this duration to all zones, up to each zone’s maximum. Existing schedules are unchanged; Manual durations can still be adjusted individually.</p>
						<div class="default-minutes-controls">
							<input id="default-minutes" type="number" min="1" max="2147483647" step="1" required disabled aria-describedby="default-minutes-error">
							<button id="save-default-minutes" class="button secondary" type="submit" disabled>Apply to all zones</button>
						</div>
						<p id="default-minutes-error" class="error" role="alert"></p>
					</form>
					<div class="zone-count-setting">
						<div>
							<h3>Zones on system</h3>
							<p>Zones above this number are hidden from Manual and scheduling.</p>
						</div>
						<div class="button-group">
							<button class="icon-button" id="remove-zone" aria-label="Remove a zone"><span
									data-icon="minus"></span></button>
							<input id="zone-count" type="number" min="1" max="99" step="1" value="12" aria-label="Zones on system"
								required>
							<button class="icon-button" id="add-zone" aria-label="Add a zone"><span
									data-icon="plus"></span></button>
						</div>
					</div>
					<h3>Zone names &amp; service</h3>
					<div id="settings-zone-list" class="settings-zone-list"></div>
					<section class="polling-alert-settings" aria-labelledby="polling-alert-heading">
						<h3 id="polling-alert-heading">Polling alerts</h3>
						<p id="polling-alert-state" aria-live="polite"></p>
						<button type="button" class="button secondary small" id="reset-polling-alerts">Reset polling alerts</button>
					</section>
					<div class="dialog-footer"><button class="button primary" data-close-dialog>Done</button></div>
				</dialog>
				
			</body>
			</html>
		</cfif>
	</cfcase>
</cfswitch>
