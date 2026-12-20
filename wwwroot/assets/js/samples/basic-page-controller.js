/**
 * File: basic-page-controller.js
 * This is a sample basic Page Controller template. This template
 * demonstrates loading dependencies via RequireJS and using
 * AngularJS for the controller definition.
 *
 * Note the dependecy "js/controllers-module". "js" in this case is
 * a mapping in your Require config that points to where your application's
 * modules live. This will be APPLICATION-SPECIFIC.
 *
 * Dependencies:
 *    - jquery
 *    - js/controllers-module
 *
 * Example:
 *    (start code)
 *    <script type="text/javascript">
 *       loadPageController("Area/ControllerFileName");
 *    </script>
 *    (end)
 */
define(
	[
		"jquery",
		"js/controllers-module"
	],
	function($, controllers)
	{
		"use strict";

		/*
		 * Sets up and returns a controller instance. This sample uses DI to inject the
		 * Angular scope variable. Scope contains values going to-and-from the view page.
		 */
		return controllers.controller("ControllerName", ["$scope", function($scope) {
			/*
			 * Do stuff here. Use services, etc... Should avoid doing DOM
			 * manipulation here (aside from basics like focus() or validation).
			 * That's what directives are for.
			 */
		}]);
	}
);
