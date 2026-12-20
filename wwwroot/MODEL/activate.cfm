<cfsetting showdebugoutput="false">
<cfcontent type="application/json" reset="true">
<cfscript>
	if (cgi.request_method != "POST") {
		cfheader(statuscode=405, statustext="Method Not Allowed");
		writeOutput(serializeJSON({ success = false, message = "Use POST to reactivate a username." }));
		abort;
	}

	if (!structKeyExists(form, "id") || !isValid("integer", form.id) || val(form.id) < 1) {
		cfheader(statuscode=400, statustext="Bad Request");
		writeOutput(serializeJSON({ success = false, message = "A valid username ID is required." }));
		abort;
	}

	createObject("component", "/services.utility").activateData(id=val(form.id));
	writeOutput(serializeJSON({ success = true }));
</cfscript>
