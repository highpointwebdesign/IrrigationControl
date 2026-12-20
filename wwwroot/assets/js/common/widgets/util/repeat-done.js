define(
	[
		"js/directives-module"
	],
	function(directives, $) {
		"use strict";

		return directives.directive("repeatDone", [
			'$timeout',
			function( $timeout ) {
				return {
					restrict: "A",				
					link: function(scope, el, attr) {
						if (scope.$last === true) {
							$timeout(function () {
								scope.$eval(attr.repeatDone);
							});
						}
	            }
				};
		}]);
	}
);
