component extends="/assets.object" output="false" {
	public struct function getPageData() {
		return {};
	}

	public struct function processFormData(required struct form) {
		return {};
	}

	public any function getArg(required string arg, any def) {
		if(structKeyExists(form, arguments.arg)) {
			return form[arguments.arg];
		} else if(structKeyExists(url, arguments.arg)) {
			return url[arguments.arg];
		} else if(structKeyExists(arguments, "def")) {
			return arguments.def;
		} else {
			return "";
		}
	}

	public void function getDAO(required string dao) {
		if(!structKeyExists(variables, "#arguments.dao#DAO")) {
			variables[arguments.dao & "DAO"] = new "MODEL.#arguments.dao#DAO"();
		}
	}

}