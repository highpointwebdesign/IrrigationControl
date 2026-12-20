define(
	[
		"jquery",

		"plugins/jquery.blockUI",
		"plugins/jquery.bootstrap-growl"
	],
	function($) {
		"use strict";

		var service = {
			alert: function(message, type) {
				var messageHtml = "<i class=\"fa";

				service.unblock();

				if (type === "success") {
					service.logMessage(message, type);
					messageHtml += " fa-check-circle";
				}
				else if (type === "error") {
					type = "danger";
					service.logMessage(message, type);
					messageHtml += " fa-exclamation-circle";
				}
				else if (type === "information" || type === "info") {
					type = "info";
					service.logMessage(message, type);
					messageHtml += " fa-info-circle";
				}

				messageHtml += "\"></i> " + message;
				$.bootstrapGrowl(messageHtml, { type: type });
			},

			block: function(message) {
				$.blockUI({ message: "<i class=\"fa fa-spinner\"></i> " + message });
			},

			error: function(message) {
				service.alert(message, "error");
			},

			information: function(message) {
				service.alert(message, "information");
			},

			success: function(message) {
				service.alert(message, "success");
			},

			unblock: function() {
				$.unblockUI();
			},

			logMessage: function(message, type) {
				if ("console" in window) {
					if (type === "success") {
						console.log(message);
					}
					else if (type === "danger") {
						console.error(message);
					}
					else if (type === "info") {
						console.info(message);
					}
				}
			}
		};

		return service;
	}
);