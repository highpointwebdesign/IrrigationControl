/*
*****************************************************************************
*
* GE CONFIDENTIAL
*
* Copyright (c) 2016 General Electric Company.  All rights reserved.
*
* NOTICE: This file contains material that is confidential and proprietary to
* GE and/or other developers and may be protected by patents, copyright and/or
* trade secrets. No license is granted under any intellectual property
* rights of GE except as may be provided in a duly executed agreement with GE.
* Any unauthorized reproduction or distribution of material from this file is
* expressly prohibited.  This source code is and remains the property of GE.
*
******************************************************************************
*/
define(
	[
		"jquery"
	],
	function($) {
		"use strict";

		var service = {
			passwordHasUpperCaseCharacters: function(password) {
				var upperRegex = /(?=.*[A-Z])/;
				return upperRegex.test(password);
			},

			passwordHasLowerCaseCharacters: function(password) {
				var lowerRegex = /(?=.*[a-z])/;
				return lowerRegex.test(password);
			},

			passwordHasNumericCharacters: function(password) {
				var numericRegex = /(?=.*\d)/;
				return numericRegex.test(password);
			},

			passwordHasSpecialCharacters: function(password) {
				var specialRegex = /(?=.*[!@#$%&*()])/;
				return specialRegex.test(password);
			},

			passwordPassesAllTests: function(passwordCheckFlags) {
				return (
					passwordCheckFlags.lengthFlag &&
					passwordCheckFlags.upperCaseFlag &&
					passwordCheckFlags.lowerCaseFlag &&
					passwordCheckFlags.numericFlag &&
					passwordCheckFlags.specialFlag
				);
			},

			restyleListItem: function(listItem, success){
				if(success){
					listItem.addClass("check-list");
					listItem.removeClass("check-list-no");
				} else {
					listItem.addClass("check-list-no");
					listItem.removeClass("check-list");
				}
			},

			checkPasswordComplexity: function(password, config) {
				if (!config) {
					var config = {
						passwordLength: 8,
						passwordRequiresUpperCase: true,
						passwordRequiresLowerCase: true,
						passwordRequiresNumeric: true,
						passwordRequiresSpecial: true
					};
				}

				var validPassword = {
					lengthFlag: (password.length >= config.passwordLength),
					upperCaseFlag: (config.passwordRequiresUpperCase) ? this.passwordHasUpperCaseCharacters(password) : true,
					lowerCaseFlag: (config.passwordRequiresLowerCase) ? this.passwordHasLowerCaseCharacters(password) : true,
					numericFlag: (config.passwordRequiresNumeric) ? this.passwordHasNumericCharacters(password) : true,
					specialFlag: (config.passwordRequiresSpecial) ? this.passwordHasSpecialCharacters(password) : true
				};

				return this.passwordPassesAllTests(validPassword);
			}
		};

		return service;
	}
);