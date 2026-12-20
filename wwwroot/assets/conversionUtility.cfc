component extends="/assets.object" output="false" {
	public string function dataToJSON(required struct data) {
		getUtility("conversion");

		local.keys = listToArray(structKeyList(arguments.data));

		for(k in local.keys) {
			if(isQuery(arguments.data[k])) {
				arguments.data[k] = variables.conversionUtility.convertQueryToArray(qry = arguments.data[k]);
			}
		}

		return serializeJSON(arguments.data);
	}

	public array function convertQueryToArray(required query qry){
		local.o = [];
		local.i = 1;

		for(local.row in arguments.qry) {
			for(col in structKeyList(local.row)) {
				local.o[i][col] = local.row[col];
			}
			local.i++;
		}

		return local.o;
	}

	public struct function convertQueryToStruct(required query qry, required string keyColumn){
		local.o = {};
		local.i = 1;

		for(local.row in arguments.qry) {
			for(col in structKeyList(local.row)) {
				if(col neq keyColumn) {
					local.o[local.row[keyColumn]][col] = local.row[col];
				}
			}
			local.i++;
		}

		return local.o;
	}
}