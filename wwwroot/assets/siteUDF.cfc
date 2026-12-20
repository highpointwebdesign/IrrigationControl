component extends="/assets.object" output="false" {
	public string function superCleanPhone(required string phoneNumber) {
		getUtility("format");
		return variables.formatUtility.superCleanPhone(phoneNumber = arguments.phoneNumber);
	}

	public string function phoneFormat(required string phoneNumber) {
		getUtility("format");
		return variables.formatUtility.phoneFormat(phoneNumber = arguments.phoneNumber);
	}


	/*
		I check to see if the user has a specific permission, role doesnt matter;
		I accept a list of permissions;
		If passing in a list, there cannot be any spaces between the elements, must be (item 1,item 2, item3); it cannot be (item 1, item 2, item 3);
	*/
	public any function canPermission(
		required string RequiredPermName
		) {

		param name="session.stUserdetails.permissions" default="";

		// checks users session for the required permission;
		//	perms are CaSe SeNsItIvE so we ucase the items;
			local.__RequiredPermNameArr = listToArray( ucase(arguments.RequiredPermName) );
			local.__MissingPermNameArr = listToArray( ucase(arguments.RequiredPermName) );
			local.__userAssignedPermissionsArr = listToArray( ucase(session.stUserdetails.permissions) );
			local.__RequiredPermNameArr.retainAll(local.__userAssignedPermissionsArr);
			local.__MissingPermNameArr.removeAll(local.__userAssignedPermissionsArr);

		// returns the lenght of the array, therefore we need to check if the value returned is greater than 0;
		if ( arrayLen(local.__RequiredPermNameArr) ){
			return true
		} else {
			return false
		}
	}

	/*
		I check to see if the user has a specific role. Permissions don't matter;
		I accept a list of roles.
		If passing in a list, there cannot be any spaces between the elements, must be (item 1,item 2, item3); it cannot be (item 1, item 2, item 3);
	*/
	public boolean function isRole(
		required string RequiredRoleName
		) {

		param name="session.stUserdetails.roleName" default="User";

		// checks users session for the role name;
		variables.__RequiredRoleName = listToArray( ucase(arguments.RequiredRoleName) );
		variables.__isRoleUser = listToArray( ucase(session.stUserdetails.roleName) );
		variables.__RequiredRoleName.retainAll(variables.__isRoleUser);

		// returns the length of the array, therefore we need to check if the value returned is greater than 0;
		if (arrayLen(variables.__RequiredRoleName) gt 0){
			return true
		} else {
			return false
		}
	}

	/*
	I check to see if the user has a specific role and specific permission
	*/
	public any function isRoleAndCanPermission(
		required string RequiredRoleName,
		required string RequiredPermName
		) {

		// //	checking user's assigned role
		local.isRequiredRole = application.siteUDF.isRole(
			RequiredRoleName = arguments.RequiredRoleName
		);
		// // checking user's assigned permissions
		if( listLen(arguments.RequiredPermName) ){
			local.hasRequiredPermission = application.siteUDF.canPermission(
				RequiredPermName = arguments.RequiredPermName
			);
		} else {
			local.hasRequiredPermission = false;
		}

		//	if user is a specific role AND has a specific permission, return true; otherwise return false
		if ( (local.isRequiredRole eq true) && (local.hasRequiredPermission eq true) ){
			return true
		} else {
			return false
		}
	}

	/*
	I check to see if the user has a specific role OR specific permission
	*/
	public any function isRoleOrCanPermission(
		required string RequiredRoleName,
		required string RequiredPermName
		) {

		//	checking user's assigned role
		local.isRequiredRole = application.siteUDF.isRole(
			RequiredRoleName = arguments.RequiredRoleName
		);

		// // checking user's assigned permissions
		if( listLen(arguments.RequiredPermName) ){
			local.hasRequiredPermission = application.siteUDF.canPermission(
				RequiredPermName = arguments.RequiredPermName
			);
		} else {
			local.hasRequiredPermission = false;
		}

		//	if user is a specific role OR has a specific permission, return true; otherwise return false
		if ( (local.isRequiredRole eq true) || (local.hasRequiredPermission eq true) ){
			return true
		} else {
			return false
		}
	}

	/*
	* I get an application setting from the main application settings
	*
	* @key The setting name to get
	*/
	public string function getSetting(required string key) {
		return application[arguments.key];
	}

	public string function fillInTemplate(
		required struct map,
		required string template) {

		var str = arguments.template;
		var k = '';

		loop list="#structkeylist(arguments.map)#" index="k"{
			str = replaceNoCase(str, "{{#k#}}", arguments.map[k], "ALL");
		}

		return str;
	}

}