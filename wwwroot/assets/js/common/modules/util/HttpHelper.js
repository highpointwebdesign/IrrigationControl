define(["modules/util/FuncTools"], function(FuncTools) {
	"use strict";

	var HttpHelper = {
		/**
		 * Function: urlEncodeObject
		 * Takes an object (map) and turns it into a URL-encoded string.
		 *
		 * Parameters:
		 *    obj - Object to transform
		 */
		urlEncodeObject: function(obj) {
			return FuncTools.map(
				obj,
				function(v, k) { return k + "=" + v; }
			).join("&");
		}
	};

	return HttpHelper;
});