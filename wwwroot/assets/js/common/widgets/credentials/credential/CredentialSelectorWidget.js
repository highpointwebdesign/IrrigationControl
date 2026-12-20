require(
	[
		"jquery",
		"hbs/handlebars",
		"ge/services/AlertService",
		"js/services/CredentialService",

		"hbs!widgets/credentials/credential/CredentialSelectorWidgetTemplate",

		"jqueryui"
	],
	function(
		$,
		handlebars,
		alertService,
		credentialService,
		credentialSelectorWidgetTemplate
	) {
		"use strict";

		/*
		 * Initialize the control once everything is rendered.
		 */
		var initialize = function(options) {
			var el = $("#" + options.id);

			if (options.change) {
				el.on("change", options.change);
			}
		};

		/*
		 * Renders the select input options
		 */
		var renderOptions = function(options, credentials) {
			var priorCategory = "";
			var html = "<option value=\"\">Select a Credential</option>";

			for (var index = 0; index < credentials.length; index++) {
				if(priorCategory !== credentials[index].CATEGORY){
					html += "<optgroup label=\"" + credentials[index].CATEGORY + "\" />";
				}
				priorCategory = credentials[index].CATEGORY;

				html += "<option value=\"" + credentials[index].CREDENTIALID + "\"";

				if (options.selected && options.selected === credentials[index].CREDENTIALID) {
					html += " selected=\"selected\"";
				}

				html += ">&nbsp;&nbsp;" + credentials[index].ALIAS + "</option>";
			}

			$("#" + options.id).html(html);
		};

		/*
		 * Build our widget
		 */
		$.widget("credentials.credentialSelector", {
			options: {
				id: "credential",
				selected: null,
				change: null,
				disabled: ""
			},

			_create: function() {
				var html = credentialSelectorWidgetTemplate({
					id: this.options.id,
					disabled: this.options.disabled
				});

				this.element.append(html);
				this.reload();
			},

			/*
			 * Returns an object with the selected credentials's ID and name.
			 */
			getSelected: function() {
				var el = $("#" + this.options.id + " option:selected");

				if (el.length) {
					return {
						id: window.parseInt(el.val(), 10),
						credential: el.html()
					};
				}

				return null;
			},

			/*
			 * Reload this control's data and repopulate the dropdown.
			 */
			reload: function() {
				var self = this;

				credentialService.getTempCredentials().then(
					function(response) {
						renderOptions(self.options, response.credentials);
						initialize(self.options);
					},

					function() {
						alertService.error("There was a problem getting credentials");
					}
				);
			},

			/*
			 * Retrieve the value only
			 */
			val: function() {
				return window.parseInt($("#" + this.options.id + " option:selected").val(), 10);
			}
		});
	}
);
