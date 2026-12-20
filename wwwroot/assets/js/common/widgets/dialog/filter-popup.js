/**
 * Class: filter-popup
 * This widget allows you to define markup that is put into a
 * popup and displayed when a trigger element is clicked. This
 * is used to build filter widgets.
 *
 *
 */
define(
	[
		"js/directives-module",
		"jquery",
		"modules/util/FuncTools"
	],
	function(directives, $, FuncTools) {
		"use strict";

		return directives.directive("filterPopup", [function() {
			var _generateDom = function(html) {
				html += "<button type=\"button\" class=\"btn btn-primary filter-popup-apply\">Apply</button>&nbsp;";
				html += "<button type=\"button\" class=\"btn filter-popup-clear\">Reset</button>";

				return html;
			};

			return {
				restrict: "A",
				scope: {
					placement: "=",
					title: "=",

					onApply: "=",
					onClear: "=",
					onInitialize: "=",
					onShown: "="
				},
				link: function(scope, el, attr) {
					el.ready(function() {
						var
							thisElId = "#" + el[ 0 ].id,
							triggerEl = $(thisElId).children(":first"),
							formEl = $(thisElId).children("form"),
							inputEls = $(formEl[0]).find(":input"),
							popup = {};

						if (formEl.length <= 0) throw "You must provide a form element for a filter popup";
						if (inputEls.length <= 0) throw "You must provide some type of form elements for your filter popup";

						/*
						 * Assemble all the info we'll need... This object will also contain
						 * methods for opening/closing the popup.
						 */
						popup = {
							title: scope.title,
							triggerEl: $(triggerEl[0]),
							html: _generateDom($(formEl[0]).html()),
							placement: (scope.placement === undefined) ? "bottom" : scope.placement,
							inputElIds: FuncTools.map(inputEls, function(i) { return i.id; }),
							popoverInstance: null,

							hide: function() {
								this.popoverInstance.hide();
							},

							show: function() {
								this.popoverInstance.show();
							},

							toggle: function() {
								this.popoverInstance.toggle();
							}
						};

						/*
						 * Delete the original FORM. We are going to re-create it
						 * inside a popover.
						 */
						$(formEl[0]).remove();

						popup.triggerEl.addClass("popover-dismiss");
						popup.triggerEl.attr("data-bs-toggle", "popover");

						popup.popoverInstance = new window.bootstrap.Popover(popup.triggerEl[0], {
							html: true,
							placement: popup.placement,
							trigger: "click",
							title: popup.title,
							content: popup.html
						});

						/*
						 * Call onInitialize, if provided, after initializing
						 * the popover.
						 */
						if (scope.onInitialize !== undefined) scope.onInitialize(popup);

						/*
						 * When the popover is triggered focus on the first
						 * element. Call any custom event handler.
						 */
						popup.triggerEl[0].addEventListener("shown.bs.popover", function() {
							$("#" + popup.inputElIds[0]).focus();
							if (scope.onShown !== undefined) scope.onShown(popup);
						});

						/*
						 * When the apply button is clicked gather up an array of
						 * objects, each with a key/value pair where the key is the
						 * form element ID, and the value is the value from the element.
						 * Once collected call the user supplied apply function.
						 */
						$(thisElId).on("click", ".filter-popup-apply", function() {
							var packet = FuncTools.mapArrayToObject(popup.inputElIds, function(inputId) {
								return {
									key: inputId,
									value: $("#" + inputId).val()
								};
							});

							if (scope.onApply !== undefined) scope.onApply(packet, popup);
						});

						/*
						 * When the clear button is clicked call the user supplied
						 * clear function.
						 */
						if (scope.onClear !== undefined) {
							$(thisElId).on("click", ".filter-popup-clear", function() { scope.onClear(popup); });
						}

						/*
						 * Ensure that clicking outside the popover closes it
						 */
						$("body").on("click", function(e) {
							var t = document.querySelector(thisElId + " > [data-bs-toggle='popover']");
							var popover = document.querySelector(".popover");

							if (t && t !== e.target && !t.contains(e.target) && (!popover || !popover.contains(e.target))) {
								popup.popoverInstance.hide();
							}
						});
					});
				},
				template: ""
			};
		}]);
	}
);
