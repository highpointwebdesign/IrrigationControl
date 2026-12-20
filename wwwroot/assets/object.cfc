component output="false" {
	public object function init() {
		return this;
	}

	public void function getUtility(required string utility) {
		if(!structKeyExists(variables, "#arguments.utility#Utility")) {
			variables[arguments.utility & "Utility"] = new "assets.utility.#arguments.utility#Utility"();
		}
	}

	public struct function getObjectMetaData() {
		return getMetaData(this);
	}

	public string function getObjectName() {
		return getMetaData(this).name;
	}

	public array function getObjectFunctions() {
		local.funcs = getMetaData(this).functions;
		local.rtn = [];
		for(local.func in local.funcs) {
			local.s = [];

			if(len(local.func.access)) arrayAppend(local.s, local.func.access);
			if(len(local.func.returnType)) arrayAppend(local.s, local.func.returnType);
			arrayAppend(local.s, "function");
			arrayAppend(local.s, local.func.name & "(");

			local.a = [];
			for(local.p in local.func.parameters) {
				local.t = "";
				if(local.p.required) local.t &= "required ";
				if(len(local.p.type)) local.t &= local.p.type & " ";
				if(len(local.p.name)) local.t &= local.p.name & " ";

				arrayAppend(local.a, local.t);
			}

			if(arrayLen(local.a)) arrayAppend(local.s, arrayToList(local.a, ", "));

			arrayAppend(local.s, ")");

			arrayAppend(
				local.rtn, 
				arrayToList(local.s, " ")
			);
		};

		return local.rtn;
	}
}