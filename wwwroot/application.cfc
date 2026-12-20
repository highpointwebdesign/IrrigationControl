component extends="/assets.controller" output="false" {
	this.name = hash( getCurrentTemplatePath() );

	this.clientManagement = false;
	this.sessionManagement = true;
	this.sessionTimeout = CreateTimeSpan(0,2,0,0);	//days, hours, minutes, seconds
	this.clientCookies = true;
	this.dotNotationUpperCase = false;

	// 	enables getters and setters
	this.invokeImplicitAccessor = true;

	// //	mail server
	// this.mailservers =[ {
	// 		  host: 'localhost'
	// 		, port: 25
	// 		, username: ''
	// 		, password: ''
	// 		, ssl: false
	// 		, tls: false
	// 		, lifeTimespan: createTimeSpan(0,0,1,0)
	// 		, idleTimespan: createTimeSpan(0,0,0,10)
	// 	}];

		// database connectionString
		// application.dbAuth.ServerAddr = 'localhost';
		// application.dbAuth.ServerPort = '3306';
		// application.dbAuth.UserName   = 'root';
		// application.dbAuth.Password	  = 'password';
		// application.dbAuth.Database   = 'newdb';

	//	datasources
		// this.datasources["main"] = {
		//       class: 'com.mysql.cj.jdbc.Driver'
		//     , bundleName: 'com.mysql.cj'
		//     , bundleVersion: '8.0.30'
		//     , connectionString: 'jdbc:mysql://#application.dbAuth.ServerAddr#:#application.dbAuth.ServerPort#/#application.dbAuth.Database#?useUnicode=true&characterEncoding=UTF-8&zeroDateTimeBehavior=EXCEPTION&tinyInt1isBit=true&serverTimezone=America/Chicago&autoReconnect=true&maxReconnects=3&jdbcCompliantTruncation=true&useOldAliasMetadataBehavior=true&allowMultiQueries=true'
		//     , username: '#application.dbAuth.UserName#'
		//     , password: "#application.dbAuth.Password#"
		//     // optional settings
		//     , connectionLimit:-1 // default:-1
		//     , liveTimeout:15 // default: -1; unit: minutes
		//     , alwaysSetTimeout:true // default: false
		//     , validate:false // default: false
		// };

	this.datasources["irrigation"] = {
		class: "org.sqlite.JDBC",
		connectionString: "jdbc:sqlite:" & expandPath("../data/irrigation.db") & "?foreign_keys=on&busy_timeout=5000"
	};

	this.defaultdatasource = "irrigation";	// for queries that don't set a datasource	


	boolean function onApplicationStart() {
		application.rootPath = "#expandPath('/')#";
		application.datasource="main";
		
		application.actionCache = {};

		//	call footer
		application.footer = getFooter();

		return true;
	}

	void function onApplicationEnd(struct application) {}

	boolean function onSessionStart() {
		session.loggedin = false;

    return true;
	}

	string function getFooter(){
		var footer = "<footer>
	        	        <!-- content -->
        <div class='hide' role='alert' id='alertBox'>
				  <button type='button' class='close' data-dismiss='alert' aria-label='Close'><span aria-hidden='true'>&times;</span></button>
				  <strong><span id='alertStrongText'></span>!</strong> <span id='alertText'></span>
				</div>
        <!-- /content -->
	          <div class='pull-left footer-text-left' >
	            My Projects
	          </div>
	          <div class='pull-right'>
	            <cfoutput>
					ALVIN (<a href='/?go=about.updates' style='text-decoration:underline;'>ver. 0.1</a>)
					&bull; Version: #server.lucee.version#
	            </cfoutput>
	          </div>
	          <div class='clearfix'></div>

	        </footer>";
		return footer;
	}

	void function onSessionEnd(struct application, struct session) {}

	private string function findViewFile(required string relativePath) {
		var currentPath = expandPath("/VIEW");
		var resolvedPath = "VIEW";
		var parts = listToArray(arguments.relativePath, "/");

		for (var part in parts) {
			var matchedName = "";
			var candidate = currentPath & "/" & part;
			if (fileExists(candidate) || directoryExists(candidate)) {
				matchedName = part;
			} else if (directoryExists(currentPath)) {
				for (var entry in directoryList(currentPath, false, "name")) {
					if (compareNoCase(entry, part) == 0) {
						matchedName = entry;
						break;
					}
				}
			}
			if (!len(matchedName)) {
				return "";
			}
			currentPath &= "/" & matchedName;
			resolvedPath &= "/" & matchedName;
		}

		return fileExists(currentPath) ? resolvedPath : "";
	}

	boolean function onRequestStart(string targetPage) {
			if (reFindNoCase("^/api\.cfm($|/)", arguments.targetPage)) {
				return true;
			}
		request.pageData = {};
		request.formData = {};

		// try {

			//	reset the application
			if(structKeyExists(URL, 'reset') || structKeyExists(URL, 'resetapp')){
				writeOutput('<div style="background-color:##31CE87; color:##ffffff; text-align:center" class="animate__rubberBand">Application settings have been reloaded.</div>');
				try{
					structDelete(application, 'siteSettings')
				} catch (any e){
					//	silently catch errors
					//	this only produces errors if the same url is hit back to back (F5 refresh); otherwise we would not need this here;
				}
				onSessionStart();
			}

			if(!structKeyExists(session, "stUserDetails")) {
				//	session.stUserDetails.isLoggedIn = false;
				// here you can add a list of folders (or files) that could be excluded from requiring a login
				//if(
				//	cgi.QUERY_STRING does not contain 'go=dashboard' &&
				//	cgi.QUERY_STRING does not contain 'go=authenticate'
				// && cgi.QUERY_STRING does not contain 'go=dashboard'
				//	) {
				//  location(url="/?go=authenticate.callback", addToken="false");
				// }
			}

			//	URL tampering detection
			// 	throw("Not a valid page.");
			// 	abort;
			// }

			//	if not go action is provided, send the user to the main dashboard page.
			if(!structKeyExists(url, "go")) {
				location(url = "/?go=index", addtoken = "false");
			}

			request.path = getDirectoryFromPath(getCurrentTemplatePath());

			request.action = { viewPath = "VIEW/404.cfm" };
			local.actionName = reReplace(url.go, "^/", "");
			if (reFind("^[A-Za-z0-9_-]+([./][A-Za-z0-9_-]+)*$", local.actionName)) {
				local.actionName = replace(local.actionName, "/", ".", "all");
				local.actionPath = replace(local.actionName, ".", "/", "all");

				lock scope="application" type="exclusive" timeout="10" {
					if (!structKeyExists(application.actionCache, local.actionName)) {
						local.action = {};
						local.viewPath = "";
						if (listLen(local.actionName, ".") == 1) {
							local.viewPath = findViewFile(local.actionPath & "/index.cfm");
						}
						if (!len(local.viewPath)) {
							local.viewPath = findViewFile(local.actionPath & ".cfm");
						}
						if (!len(local.viewPath) && listLen(local.actionName, ".") == 1) {
							local.viewPath = findViewFile(local.actionPath & "/" & local.actionPath & ".cfm");
						}

						local.controllerPath = findViewFile(local.actionPath & "Controller.cfc");
						if (!len(local.controllerPath) && listLen(local.actionName, ".") == 1) {
							local.controllerPath = findViewFile(local.actionPath & "/" & local.actionPath & "Controller.cfc");
						}
						if (len(local.controllerPath)) {
							local.action.controllerPath = replace(left(local.controllerPath, len(local.controllerPath) - 4), "/", ".", "all");
						}

						local.jsPath = findViewFile(local.actionPath & ".js");
						if (!len(local.jsPath) && listLen(local.actionName, ".") == 1) {
							local.jsPath = findViewFile(local.actionPath & "/" & local.actionPath & ".js");
						}
						if (len(local.jsPath)) {
							local.action.pageControllerPath = left(local.jsPath, len(local.jsPath) - 3);
						}

						if (len(local.viewPath)) {
							local.action.viewPath = local.viewPath;
							application.actionCache[local.actionName] = local.action;
						} else {
							local.action.viewPath = "VIEW/404.cfm";
						}
						request.action = local.action;
					} else {
						request.action = application.actionCache[local.actionName];
					}
				}
			}

			// 	define the data access objects
			//	getDAO("mail");

				// execute page controller and get data ready
				if(structKeyExists(request.action, "controllerPath")) {
					local.pageController = new "#request.action.controllerPath#"();

			 		if(!structIsEmpty(form)) {
						request.formData = local.pageController.processFormData(form);

						if(isStruct(request.formData) && structKeyExists(request.formData, "redirect") && structKeyExists(request.formData, "params") ) {
							location( url="?go=#request.formData.redirect##request.formData.params#", addtoken="false" );
						} else if(isStruct(request.formData) && structKeyExists(request.formData, "redirect") ) {
							location( url="?go=#request.formData.redirect#", addtoken="false" );
						}
					}

					if(structKeyExists(local.pageController, "getPageData")) {
						request.pageData = local.pageController.getPageData();
					}
				}

				//	this section allows for the ability to make ajax calls
				if( structKeyExists(url, "json") ) {
					getUtility("conversion");

					if(isStruct(request.formData) && !structIsEmpty(request.formData)) {
						content type="application/json" variable="#toBinary(toBase64(variables.conversionUtility.dataToJSON(data = request.formData)))#";
						abort;
					} else if(isArray(request.formData) && arrayLen(request.formData) > 0) {
						content type="application/json" variable="#toBinary(toBase64(serializeJSON(request.formData)))#";
						abort;
					} else if(isStruct(request.pageData) && !structIsEmpty(request.pageData)) {
						content type="application/json" variable="#toBinary(toBase64(variables.conversionUtility.dataToJSON(data = request.pageData)))#";
						abort;
					} else if(isArray(request.pageData) && arrayLen(request.pageData) > 0) {
						content type="application/json" variable="#toBinary(toBase64(serializeJSON(request.pageData)))#";
						abort;
					} else {
						content type="application/json" variable="#toBinary(toBase64(variables.conversionUtility.dataToJSON(data = { "pageData": request.pageData, "formData": request.formData })))#";
						abort;
					}
				}

			// }

		// catch(any e) {
		//	this should be written to a log file rather than dumped to the screen
		//	we'll add a commment here about it and then never come back to it.
		// 	writeDump(e);
		// 	abort;
		// 	// location(url = "?go=dashboard", addtoken = "false");
		// }

		return true;
	}

	void function onRequestEnd(string targetPage) {}

	void function onCFCRequest(string cfcName, string methodName, struct args) {}

	//void function onError(struct exception, string eventName) {
		//	this could be cleaned up a bit rather than having this code in the Application.cfc file
		// dump(exception);
		// writeOutput('<!-- page content -->');
	    //     writeOutput('<div class="right_col" role="main">');
	    //       writeOutput('<div class="">');
	    //         writeOutput('<div class="page-title">');
	    //           writeOutput('<div class="title_left">');
	    //             writeOutput('<h3>System Error</h3>');
	    //           writeOutput('</div>');
	    //         writeOutput('</div>');

	    //         writeOutput('<div class="clearfix"></div>');

	    //         writeOutput('<div class="row">');
	    //           writeOutput('<div class="col-md-12 col-sm-12 col-xs-12">');
	    //             writeOutput('<div class="x_panel">');
	    //               writeOutput('<div class="x_title">');
	    //                 writeOutput('<h2>Error</h2>');
	    //                 writeOutput('<div class="clearfix"></div>');
	    //               writeOutput('</div>');
	    //               writeOutput('<div class="x_content">');
	    //                   writeDump(exception);
	    //               writeOutput('</div>');
	    //             writeOutput('</div>');
	    //           writeOutput('</div>');
	    //         writeOutput('</div>');
	    //       writeOutput('</div>');
	    //     writeOutput('</div>');
	    //  writeOutput('<!-- /page content -->');
		// include "/VIEW/500.cfm";
	//}

	void function onAbort(string targetPage) {
		// dump("request " & targetPage & " ended with an abort!");
	}

	void function onDebug(struct debuggingData) {
		// dump(var: debuggingData, label: "debug information");
	}

	void function onMissingTemplate(string targetPage) {
		// echo("missing: " & targetPage);
	}
}
