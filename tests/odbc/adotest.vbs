' Mirrors SOLIDWORKS CAM's database check: set ConnectionString, then Open("") and query.
On Error Resume Next
Set c = CreateObject("ADODB.Connection")
c.ConnectionString = "Driver={CAMWorks SQLite3 ODBC Driver};Database=C:\swtests\odbctest.db;"
c.Open ""
If Err.Number <> 0 Then WScript.Echo "OPEN FAILED 0x" & Hex(Err.Number) & " " & Err.Description : WScript.Quit 1
Set r = c.Execute("SELECT sqlite_version() AS v, count(*) AS n FROM t")
If Err.Number <> 0 Then WScript.Echo "QUERY FAILED 0x" & Hex(Err.Number) & " " & Err.Description : WScript.Quit 2
WScript.Echo "OK sqlite " & r.Fields("v").Value & ", rows " & r.Fields("n").Value
c.Close
