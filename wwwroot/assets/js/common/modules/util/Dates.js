// Copyright 2013-2014 Adam Presley. All rights reserved
// Use of this source code is governed by the MIT license
// that can be found in the LICENSE file.

define(
	[
		"jquery"
	],
	function($) {
		"use strict";

		return {
			
			parseTime: function(theValue) {
				var
					re = null,
					theDate = new Date(),
					tempHours = -1,
					tempMinutes = 0,
					pos = 0,

					hours = -1,
					minutes = 0,
					result = {};


				theValue = "" + theValue;

				/*
				* Force uppercase, and remove anything that isn't a number.
				* i.e. A, P, or colon
				*/
				theValue = theValue.toUpperCase().replace(/[^0-9AP:]/g, "");
				if(theValue == "") {
					return null;
				}


				/*
				* Single or double digits; presume these are hours
				*/
				re = /^\d{1,2}$/;
				if(re.test(theValue)) {
					tempHours = window.parseInt(theValue, 10);
				}

				re = /^\d{1,2}[AP]$/; /* 1p, 11a */
				if(re.test(theValue)) {
					tempHours = window.parseInt(theValue.substring(0, theValue.length - 1));
				}


				/*
				* Three digits; presume first is hours, last two are minutes
				*/
				re = /^\d{3}$/;
				if(re.test(theValue)) {
					tempHours = window.parseInt(theValue.substring(0, 1), 10);
					tempMinutes = window.parseInt(theValue.substring(1), 10);
				}


				/*
				* Four digits; presume hhmm
				*/
				re = /^\d{4}$/;
				if(re.test(theValue)) {
					tempHours = window.parseInt(theValue.substring(0, 2), 10);
					tempMinutes = window.parseInt(theValue.substring(2), 10);
				}


				/*
				* 12:30 or 1:40
				*/
				re = /^\d{1,2}:\d{2}:?\d{0,2}$/;
				if(re.test(theValue)) {
					pos = theValue.indexOf(":");
					tempHours = window.parseInt(theValue.substring(0, pos));
					tempMinutes = window.parseInt(theValue.substring(pos + 1, pos + 3));
				}



				/*
				* 730A, 1230p
				*/
				re = /^\d{3,4}[AP]$/;
				if(re.test(theValue)) {
					if(theValue.length === 4) {
						tempHours = window.parseInt(theValue.substring(0, 1), 10);
						tempMinutes = window.parseInt(theValue.substring(1, 3), 10);
					}
					else {
						tempHours = window.parseInt(theValue.substring(0, 2), 10);
						tempMinutes = window.parseInt(theValue.substring(2, 4), 10);
					}
				}


				/*
				* 4:30A, 12:30P
				*/
				re = /^\d{1,2}:\d{2}[AP]$/;
				if(re.test(theValue)) {
					if(theValue.length === 5) {
						tempHours = window.parseInt(theValue.substring(0, 1), 10);
						tempMinutes = window.parseInt(theValue.substring(2, 4), 10);
					}
					else {
						tempHours = window.parseInt(theValue.substring(0, 2), 10);
						tempMinutes = window.parseInt(theValue.substring(3, 5), 10);
					}
				}

				if (tempMinutes.toString().trim().length === 1) {
					tempMinutes = "0" + tempMinutes.toString().trim();
				}

				/*
				* PM; do appropriate math
				*/
				if(theValue.substring(theValue.length - 1) == "P") {
					if(tempHours != 12)tempHours += 12;
				}

				if(theValue.substring(theValue.length - 1) == "A") {
					if(tempHours == 12) tempHours = 0;
				}

				if(tempHours >= 24) { tempHours %= 12; }

				result.hours = tempHours;
				result.minutes = tempMinutes;
				result.asString = "" + tempHours + ":" + tempMinutes + ":" + "00";
				result.asDate = new Date(theDate.getYear(), theDate.getMonth(), theDate.getDate(), tempHours, tempMinutes , 0);

				return result;
			}
		}

	}
	
);