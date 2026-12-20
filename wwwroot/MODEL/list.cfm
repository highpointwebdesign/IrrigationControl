<cfsetting showdebugoutput="false">
<cfcontent type="application/json" reset="true">
<cfscript>
	variables.users = createObject("component", "/services.utility").listData(isActive = "1,0");
	variables.response = [];

	for (variables.row = 1; variables.row <= variables.users.recordCount; variables.row++) {
		arrayAppend(variables.response, {
			id = variables.users.id[variables.row],
			userName = variables.users.userName[variables.row],
			isActive = variables.users.isActive[variables.row]
		});
	}

	writeOutput(serializeJSON(variables.response));
</cfscript>
