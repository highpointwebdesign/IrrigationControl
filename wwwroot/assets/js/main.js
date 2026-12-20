
/**
 * File: main.js
 * Creates a global window variable named *main* which contains
 * pathing and setup info. The second, optional argument of *viewData*,
 * if provided as an object, will be put into the window scope as *viewData*.
 *
 * Dependencies:
 *    - ConfigContainer
 */

window.loadPageController = function(controllerName, viewData) {
	require(
		[
			"common/utility/ConfigContainer"
		],
		function(ConfigContainer) {
			window.WorkforcePortal = new ConfigContainer(
				window.siteName,
				{
					basePath: "/" + window.siteName + "/WorkforcePortal",
					dateFormat: window.dateFormat
				},
				"WorkforcePortal"
			);

			window.viewData = viewData;
			require(["views/" + controllerName + "Controller"]);
		}
	);
};

window.util = {
	buildUrl: function(action, params) {
		var split = action.split(".");
		var result = WorkforcePortal.basePath + "/index.cfm/" + split.join("/");

		if (params !== undefined && util.keyCount(params) > 0) {
			result += "?";

			for (var it in params) {
				if (params.hasOwnProperty(it)) {
					result += it + "=" + params[it] + "&";
				}
			}
		}

		return result;
	},

	keyCount: function(obj) {
		var c = 0;

		for (var it in obj) {
			if (obj.hasOwnProperty(it)) c++;
		}

		return c;
	},

	isTouchDevice: function() {
		var touch = false;

		try {
			touch = window.DocumentTouch && document instanceof DocumentTouch;
		}
		catch(e) {
			touch = false;
		}

		touch = "ontouchstart" in window;
		return touch;
	}
};