define(
	[
		"jquery",
		"js/directives-module"
	],

	function( $, directives )
	{
		"use strict";

		return directives.directive( "watchChange", function( $parse ) {
			return {
				link: function( scope, element, attrs ) {
					
					var expressionHandler = $parse( attrs.watchChange );
					
					element.on( "change", function() {
						scope.$apply( function () {
							expressionHandler( scope, { attrs: attrs } );
						});
					});
				}
			};
		});
	}
);