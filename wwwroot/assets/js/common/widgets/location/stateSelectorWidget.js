require(
	[
		"jquery",
		"hbs/handlebars",
		"ge/services/AlertService",
		"js/services/CredentialService",

		"hbs!widgets/location/stateSelectorWidgetTemplate",

		"jqueryui"
	],
	function(
		$,
		handlebars,
		alertService,
		credentialService,
		stateSelectorWidgetTemplate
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
		var renderOptions = function(options, states) {
			var html = "<option value=\"\">Select a State</option>";

			for (var index = 0; index < states.length; index++) {
				html += "<option value=\"" + states[index].stateID + "\"";

				if (options.selected && options.selected === states[index].stateID) {
					html += " selected=\"selected\"";
				}

				html += ">" + states[index].StateAbbr + "</option>";
			}

			$("#" + options.id).html(html);
		};

		/*
		 * Build our widget
		 */
		$.widget("credentials.stateSelector", {
			options: {
				id: "stateId",
				selected: null,

				change: null,
				disabled: ""
			},

			_create: function() {
				var html = stateSelectorWidgetTemplate({
					id: this.options.id,
					disabled: this.options.disabled
				});

				this.element.append(html);
				this.reload();
			},

			/*
			 * Returns an object with the selected state's ID and name.
			 */
			getSelected: function() {
				var el = $("#" + this.options.id + " option:selected");

				if (el.length) {
					return {
						id: window.parseInt(el.val(), 10),
						certification: el.html()
					};
				}

				return null;
			},

			/*
			 * Reload this control's data and repopulate the dropdown.
			 */
			reload: function() {
				var self = this;

				credentialService.getCertificationStates().then(
					function(response) {
						renderOptions(self.options, response.CertificationStates);
						initialize(self.options);
					},

					function() {
						alertService.error("There was a problem getting the certification states list.");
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
