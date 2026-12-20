/**
 * Class: ConfigContainer
 * This class provides a simple object that contains common pathing information
 * and any additional necessary configuration data you pass in. The CSS
 * and JS paths are from root, however if a subapp is defined, like *tempaccess*,
 * sub-paths are defined too.
 *
 * Dependencies:
 *    - jquery
 */
define(["jquery"], function($) {
	return function(siteName, config, subapp) {
		var result = {
			siteName: siteName,
			subapp: (subapp) ? subapp : "",
			cssPath: "/assets/css",
			jsPath: "/assets/js"
		};

		if (subapp)
		{
			result.subCssPath = "/" + siteName + "/" + subapp + "/assets/css";
			result.subJsPath = "/" + siteName + "/" + subapp + "/assets/js";
		}

		result = $.extend(result, config);
		return result;
	};
});