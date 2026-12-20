require(
	[
		"jquery",
		"hbs/handlebars",
		"ge/services/AlertService",
		"js/services/CredentialService",

		"hbs!widgets/credentials/certification/CertificationSelectorWidgetTemplate",

		"jqueryui"
	],
	function($, handlebars, alertService, credentialService, certificationSelectorWidgetTemplate) {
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
		var renderOptions = function(options, certifications) {
			var html = "<option value=\"\">Select a Certification</option>";

			for (var index = 0; index < certifications.length; index++) {
				html += "<option value=\"" + certifications[index].CERTID + "\"";

				if (options.selected && options.selected === certifications[index].CERTID) {
					html += " selected=\"selected\"";
				}

				html += ">" + certifications[index].CERTNAME + "</option>";
			}

			$("#" + options.id).html(html);
		};

		/*
		 * Build our widget
		 */
		$.widget("credentials.certificationSelector", {
			options: {
				id: "certification",
				selected: null,

				change: null,
				disabled: "",
				tempID:0
			},

			_create: function() {
				var html = certificationSelectorWidgetTemplate({
					id: this.options.id,
					disabled: this.options.disabled
				});

				this.element.append(html);
				this.reload(this.options.tempID);
			},

			/*
			 * Returns an object with the selected certification's ID and name.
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
			reload: function(tempID) {
				var self = this;

				credentialService.getProfLicenses(tempID).then(
					function(response) {
						renderOptions(self.options, response.certifications);
						initialize(self.options);
					},

					function() {
						alertService.error("There was a problem getting your certifications");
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