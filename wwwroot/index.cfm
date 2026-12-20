<cfparam name="url.go" default="/">
<cf_mainLayout>
	<cftry>
		<cfinclude template="/#request.action.viewPath#" />

		<cfcatch type="any">
			<cfinclude template="view/500.cfm" />
		</cfcatch>
	</cftry>
</cf_mainLayout>
