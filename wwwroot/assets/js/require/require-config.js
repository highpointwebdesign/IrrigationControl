var require = {
	baseUrl: "/",

	paths: {
		"basejs": "assets/js",
		"common": "assets/js/common",
		// "ge": "assets/js/ge",
		"plugins": "assets/js/common/plugins",
		"modules": "assets/js/common/modules",
		"widgets": "assets/js/common/widgets",
		"js": "assets/js",
		"templates": "assets/templates",
		"views": "View",

		"jquery": "assets/js/common/jquery/jquery",
		"jqueryui": "assets/js/common/plugins/jquery-ui-1.10.4.custom.min",
		"widget-tools": "assets/js/common/widgets/widget-tools",
		"blockui": "assets/js/common/plugins/jquery.blockUI",
		"handlebars": "assets/js/common/handlebars-v3.0.3/handlebars-v3.0.3",
		"hbs": "assets/js/common/require-handlebars-plugin-1.0.0/hbs",
		"moment": "assets/js/common/moment/moment"
	},

	shim: {
		"plugins/bootstrap-switch": { deps: ["jquery"] },
		"jqueryui": { deps: ["jquery"] },
		"plugins/jquery.bootstrap-growl": { deps: ["jquery"] }
	},

	hbs: {
		helpers: true,
		templateExtension: "hbs",
		partialsUrl: ""
	}
};