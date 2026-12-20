<cfsetting showdebugoutput="false">
<cfcontent type="application/json" reset="true">
<cfscript>
	if (cgi.request_method != "POST") {
		cfheader(statuscode=405, statustext="Method Not Allowed");
		writeOutput(serializeJSON({ success = false, message = "Use POST to save a username." }));
		abort;
	}

	if (!structKeyExists(form, "userName") || !len(trim(form.userName))) {
		cfheader(statuscode=400, statustext="Bad Request");
		writeOutput(serializeJSON({ success = false, message = "Username is required." }));
		abort;
	}

	createObject("component", "/services.utility").saveData(userName=form.userName);
	writeOutput(serializeJSON({ success = true }));
</cfscript>