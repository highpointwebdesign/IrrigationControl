<cfscript>

</cfscript>
<cftry>
  <cfquery name="tables" datasource="irrigation">
    SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name
  </cfquery>

  <cfquery name="info" datasource="irrigation">
    SELECT sqlite_version() AS sqlite_version
  </cfquery>

  <cfoutput>
    <h3>SQLite connection OK (version #info.sqlite_version#)</h3>
    <p>Webroot: #expandPath("/")#</p>
  </cfoutput>
  <cfdump var="#tables#" label="Tables">

  <cfcatch type="any">
    <h3 style="color:red">Connection failed</h3>
    <cfoutput><p>Webroot: #expandPath("/")#</p></cfoutput>
    <cfdump var="#cfcatch.message#" label="Error">
  </cfcatch>
</cftry>