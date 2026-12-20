component  output="false" {

	public query function listData(string isActive = "1") {
		local.activeValues = reReplace(trim(arguments.isActive), "\s+", "", "all");
		if (!reFind("^(0|1|0,1|1,0)$", local.activeValues)) {
			throw(
				type = "InvalidArgument",
				message = "isActive must be '0', '1', '0,1', or '1,0'."
			);
		}

		local.options = {
			datasource = application.datasource
		};
		local.params = {
			isActive = {
				value = local.activeValues,
				cfsqltype = "cf_sql_integer",
				list = true
			}
		};
		local.sql = "SELECT id, userName, isActive FROM new_table WHERE isActive IN (:isActive) ORDER BY isActive desc, userName";
		local.qry = queryExecute(local.sql, local.params, local.options);

		return local.qry;
	}

	public void function saveData(required string userName) {
		local.options = {
			datasource = application.datasource
		};
		local.params = {
			userName = {
				value = trim(arguments.userName),
				cfsqltype = "cf_sql_varchar"
			}
		};
		local.sql = "INSERT INTO new_table (userName, isActive) VALUES (:userName, 1)";

		queryExecute(local.sql, local.params, local.options);
	}

	public void function deleteData(required numeric id) {
		local.options = {
			datasource = application.datasource
		};
		local.params = {
			id = {
				value = arguments.id,
				cfsqltype = "cf_sql_integer"
			}
		};
		local.sql = "UPDATE new_table SET isActive = 0 WHERE id = :id AND isActive = 1";

		queryExecute(local.sql, local.params, local.options);
	}

	public void function activateData(required numeric id) {
		local.options = {
			datasource = application.datasource
		};
		local.params = {
			id = {
				value = arguments.id,
				cfsqltype = "cf_sql_integer"
			}
		};
		local.sql = "UPDATE new_table SET isActive = 1 WHERE id = :id AND isActive = 0";

		queryExecute(local.sql, local.params, local.options);
	}

}
