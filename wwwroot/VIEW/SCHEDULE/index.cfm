<h2>Pets</h2>
<p>below are my pets</p>

<form id="user-form" action="MODEL/save.cfm?go=schedule" method="post">
	<label for="user-name">Username</label>
	<input id="user-name" type="text" name="userName" placeholder="Username" required>
	<button id="save-user" type="submit">Add User</button>
</form>
<p id="user-status" role="status" aria-live="polite">Loading usernames...</p>
<hr />
<ul id="user-list"></ul>

<script>
(() => {
	const form = document.getElementById("user-form");
	const saveButton = document.getElementById("save-user");
	const userList = document.getElementById("user-list");
	const status = document.getElementById("user-status");
	const listUrl = new URL("MODEL/list.cfm?go=schedule", document.baseURI);
	const deleteUrl = new URL("MODEL/delete.cfm?go=schedule", document.baseURI);
	const activateUrl = new URL("MODEL/activate.cfm?go=schedule", document.baseURI);

	async function requestJson(url, options = {}) {
		// Expanded equivalent of `{ headers: { Accept: "application/json" }, ...options }`.
		const fetchOptions = Object.assign(
			{ headers: { Accept: "application/json" } },
			options
		);
		const response = await fetch(url, fetchOptions);
		const responseText = await response.text();
		let data;

		try {
			data = JSON.parse(responseText);
		} catch {
			throw new Error(`The server returned an invalid response (HTTP ${response.status}).`);
		}

		if (!response.ok) {
			throw new Error(data.message || `The request failed (HTTP ${response.status}).`);
		}

		return data;
	}

	function renderUsers(users) {
		const items = document.createDocumentFragment();

		for (const user of users) {
			const item = document.createElement("li");
			const name = document.createElement("span");
			const userName = user.userName ?? user.USERNAME;
			const userId = user.id ?? user.ID;
			const isActive = user.isActive ?? user.ISACTIVE;
			const petLink = document.createElement("a");
			const petIcon = document.createElement("i");

			name.textContent = userName;
			item.appendChild(name);
			petLink.href = `/?go=pets.pet&id=${encodeURIComponent(userId)}`;
			petLink.setAttribute("aria-label", `View ${userName}`);
			petLink.title = `View ${userName}`;
			petIcon.className = "fa-solid fa-arrow-up-right-from-square";
			petLink.appendChild(petIcon);
			item.append(" ", petLink);

			if (Number(isActive) === 0) {
				const inactiveIcon = document.createElement("i");
				inactiveIcon.className = "fa-solid fa-eye-slash text-muted";
				inactiveIcon.dataset.action = "activate";
				inactiveIcon.dataset.userId = userId;
				inactiveIcon.title = `Reactivate ${userName}`;
				inactiveIcon.setAttribute("role", "button");
				inactiveIcon.setAttribute("tabindex", "0");
				inactiveIcon.setAttribute("aria-label", `Reactivate ${userName}`);
				item.append(" ", inactiveIcon);
			} else {
				const deleteIcon = document.createElement("i");
				deleteIcon.className = "fa-solid fa-trash-can text-danger delete-user-icon";
				deleteIcon.dataset.action = "delete";
				deleteIcon.dataset.userId = userId;
				deleteIcon.dataset.userName = userName;
				deleteIcon.title = `Remove ${userName}`;
				deleteIcon.setAttribute("role", "button");
				deleteIcon.setAttribute("tabindex", "0");
				deleteIcon.setAttribute("aria-label", `Remove ${userName}`);
				item.append(" ", deleteIcon);
			}
			items.appendChild(item);
		}

		userList.replaceChildren(items);
	}

	async function loadUsers() {
		status.textContent = "Loading usernames...";

		try {
			const users = await requestJson(listUrl);
			if (!Array.isArray(users)) {
				throw new Error("The server returned an unexpected username list.");
			}
			renderUsers(users);
			status.textContent = users.length
				? `${users.length} username${users.length === 1 ? "" : "s"} loaded.`
				: "No usernames found.";
		} catch (error) {
			status.textContent = error.message;
		}
	}

	form.addEventListener("submit", async (event) => {
		event.preventDefault();
		saveButton.disabled = true;
		status.textContent = "Saving username...";

		try {
			await requestJson(form.action, {
				method: "POST",
				body: new FormData(form)
			});
			form.reset();
			await loadUsers();
		} catch (error) {
			status.textContent = error.message;
		} finally {
			saveButton.disabled = false;
		}
	});

	async function removeUser(deleteIcon) {
		// if (deleteIcon.dataset.deleting === "true") {
		// 	return;
		// }
		// if (!window.confirm(`Remove "${deleteIcon.dataset.userName}"?`)) {
		// 	return;
		// }

		deleteIcon.dataset.deleting = "true";
		deleteIcon.setAttribute("aria-disabled", "true");
		status.textContent = "Removing username...";

		try {
			await requestJson(deleteUrl, {
				method: "POST",
				headers: {
					Accept: "application/json",
					"Content-Type": "application/x-www-form-urlencoded;charset=UTF-8"
				},
				body: new URLSearchParams({ id: deleteIcon.dataset.userId })
			});
			await loadUsers();
		} catch (error) {
			status.textContent = error.message;
			delete deleteIcon.dataset.deleting;
			deleteIcon.removeAttribute("aria-disabled");
		}
	}

	async function activateUser(inactiveIcon) {
		if (inactiveIcon.dataset.activating === "true") {
			return;
		}

		inactiveIcon.dataset.activating = "true";
		inactiveIcon.setAttribute("aria-disabled", "true");
		status.textContent = "Reactivating username...";

		try {
			await requestJson(activateUrl, {
				method: "POST",
				headers: {
					Accept: "application/json",
					"Content-Type": "application/x-www-form-urlencoded;charset=UTF-8"
				},
				body: new URLSearchParams({ id: inactiveIcon.dataset.userId })
			});
			await loadUsers();
		} catch (error) {
			status.textContent = error.message;
		} finally {
			delete inactiveIcon.dataset.activating;
			inactiveIcon.removeAttribute("aria-disabled");
		}
	}

	userList.addEventListener("click", (event) => {
		const deleteIcon = event.target.closest("[data-action='delete']");
		const inactiveIcon = event.target.closest("[data-action='activate']");
		if (deleteIcon && userList.contains(deleteIcon)) {
			removeUser(deleteIcon);
		} else if (inactiveIcon && userList.contains(inactiveIcon)) {
			activateUser(inactiveIcon);
		}
	});

	userList.addEventListener("keydown", (event) => {
		if (event.key !== "Enter" && event.key !== " ") {
			return;
		}

		const deleteIcon = event.target.closest("[data-action='delete']");
		const inactiveIcon = event.target.closest("[data-action='activate']");
		if (deleteIcon && userList.contains(deleteIcon)) {
			event.preventDefault();
			removeUser(deleteIcon);
		} else if (inactiveIcon && userList.contains(inactiveIcon)) {
			event.preventDefault();
			activateUser(inactiveIcon);
		}
	});

	loadUsers();
})();
</script>