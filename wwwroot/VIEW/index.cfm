<section class="page-heading">
	<h1>Dashboard</h1>
	<p>Monitor and control your <span id="zone-count-description">12</span>-zone irrigation system.</p>
</section>

<section class="stats-grid" aria-label="System overview">
	<article class="stat-card active-zone-card">
		<span class="stat-icon blue" data-icon="activity"></span>
		<div class="active-zone-content">
			<div>
				<h2>Active Zone</h2><strong id="active-zone">1</strong> <small id="active-status">running</small>
				<p id="active-program" class="stat-detail">Manual</p>
			</div>
			<div class="active-zone-actions">
				<button class="button primary small" id="skip-zone" type="button"
					aria-label="Skip the active zone and continue to the next zone" disabled>Skip zone</button>
				<button class="button danger small" data-stop-all type="button"
					aria-label="Stop all zones">Stop All</button>
			</div>
		</div>
	</article>
	<article class="stat-card next-zone-card">
		<span class="stat-icon amber" data-icon="calendar"></span>
		<div>
			<h2>Next Cycle</h2><strong id="next-zone">--</strong>
			<p id="next-zone-name" class="stat-detail">No zones queued</p>
		</div>
	</article>
	<article class="stat-card timer-stat-card">
		<span class="stat-icon green" data-icon="clock"></span>
		<div class="timer-readings">
			<div class="timer-reading">
				<div><h2>Current zone</h2><p>Elapsed on this zone</p></div>
				<strong id="zone-running-time">00:00</strong>
			</div>
			<div class="timer-reading">
				<div><h2>Total run</h2><p>Elapsed across all zones</p></div>
				<strong id="running-time">00:00</strong>
			</div>
		</div>
	</article>
</section>

<div class="tabs" role="tablist" aria-label="Irrigation controls">
	<button id="schedule-tab" role="tab" aria-selected="true" aria-controls="schedule-panel"
		tabindex="0">Schedule</button>
	<button id="manual-tab" role="tab" aria-selected="false" aria-controls="manual-panel"
		tabindex="-1">Manual</button>
</div>

<section id="schedule-panel" class="panel" role="tabpanel" aria-labelledby="schedule-tab">
	<div class="section-heading">
		<div>
			<h2>Scheduled Timers</h2>
			<p>Automated watering programs</p>
		</div>
		<button class="button primary small" id="new-schedule"><span data-icon="plus"></span> New</button>
	</div>
	<div id="schedule-list" class="schedule-list"></div>
</section>

<section id="manual-panel" role="tabpanel" aria-labelledby="manual-tab" hidden>
	<div class="section-heading">
		<h2 class="larger-heading">Zones</h2><span id="active-count" class="muted">1 active</span>
	</div>
	<section class="panel system-controls">
		<div>
			<h2>System Controls</h2>
			<p>Run or stop all <span id="control-zone-count">12</span> zones</p>
		</div>
		<div class="button-group">
			<button class="button primary" id="run-all"><span data-icon="play"></span> Run All</button>
			<button class="button danger" data-stop-all type="button"><span data-icon="stop"></span> Stop All</button>
		</div>
	</section>
	<div id="zone-grid" class="zone-grid"></div>
</section>