' ADO -> MSDASQL -> SQLite ODBC paths used by SOLIDWORKS CAM (Wine patches 0007/0008):
' table-direct open, row fetch/types/NULL, parameterized Command.Execute, Parameters.Item/Delete,
' Command as Recordset source, transactions. Prints PASS/FAIL per check.
On Error Resume Next
Dim fails : fails = 0
Sub Check(name, cond, detail)
  If Err.Number <> 0 Then
    WScript.Echo "FAIL " & name & " (error 0x" & Hex(Err.Number) & " " & Err.Description & ")" : fails = fails + 1 : Err.Clear
  ElseIf cond Then
    WScript.Echo "PASS " & name & " " & detail
  Else
    WScript.Echo "FAIL " & name & " " & detail : fails = fails + 1
  End If
End Sub
Set fso = CreateObject("Scripting.FileSystemObject")
If fso.FileExists("C:\swtests\adotest2.db") Then fso.DeleteFile "C:\swtests\adotest2.db"
Set c = CreateObject("ADODB.Connection")
c.ConnectionString = "Driver={CAMWorks SQLite3 ODBC Driver};Database=C:\swtests\adotest2.db;"
c.Open ""
Check "open", True, ""
c.Execute "CREATE TABLE tools (id INTEGER PRIMARY KEY, name TEXT, dia REAL, note TEXT)"
c.Execute "INSERT INTO tools VALUES (1, 'End mill', 6.35, NULL)"
c.Execute "INSERT INTO tools VALUES (2, 'Drill ''HSS''', 3.5, 'quoted')"
c.Execute "INSERT INTO tools VALUES (3, 'Chamfer', 12.0, 'x')"
Check "create/insert", True, ""

Set r = CreateObject("ADODB.Recordset")
r.Open "tools", c, 0, 1, 512   ' adOpenForwardOnly, adLockReadOnly, adCmdTableDirect
n = 0 : s = 0 : names = ""
Do While Not r.EOF
  n = n + 1 : s = s + r.Fields("dia").Value : names = names & r.Fields("name").Value & ";"
  If n = 1 Then nullOk = IsNull(r.Fields("note").Value)
  r.MoveNext : If Err.Number <> 0 Then Exit Do
Loop
r.Close
Check "table-direct rows", n = 3, n & " rows"
Check "REAL values", Abs(s - 21.85) < 0.0001, "sum " & s
Check "TEXT with quote", InStr(names, "Drill 'HSS'") > 0, names
Check "NULL", nullOk, ""

Set r = c.Execute("SELECT count(*) AS n FROM tools WHERE dia > 4")
Check "Connection.Execute select", r.Fields("n").Value = 2, r.Fields("n").Value

Set cmd = CreateObject("ADODB.Command")
Set cmd.ActiveConnection = c
cmd.CommandText = "SELECT name FROM tools WHERE dia > ? AND name <> ?"
cmd.NamedParameters = False
cmd.CommandTimeout = 15
cmd.Prepared = True
cmd.Parameters.Append cmd.CreateParameter("mindia", 5, 1, 8, 4.0)       ' adDouble, adParamInput
cmd.Parameters.Append cmd.CreateParameter("notname", 202, 1, 50, "it's") ' adVarWChar
Set r = cmd.Execute
n = 0 : Do While Not r.EOF : n = n + 1 : r.MoveNext : If Err.Number <> 0 Or n > 100 Then Exit Do
  Loop
Check "Command.Execute with parameters", n = 2, n & " rows"
cmd.Parameters.Item(0).Value = 10.0
Set r = cmd.Execute
Check "Parameters.Item(0) update", r.Fields("name").Value = "Chamfer", r.Fields("name").Value
cmd.Parameters("notname").Value = "Chamfer"
Set r = cmd.Execute
Check "Parameters(name)", r.EOF, ""
cmd.Parameters.Delete "notname"
Check "Parameters.Delete by name", cmd.Parameters.Count = 1, cmd.Parameters.Count

Set cmd2 = CreateObject("ADODB.Command")
Set cmd2.ActiveConnection = c
cmd2.CommandText = "SELECT id FROM tools ORDER BY id DESC"
Set r = CreateObject("ADODB.Recordset")
r.Open cmd2
Check "Command as Recordset source", r.Fields("id").Value = 3, r.Fields("id").Value
r.Close

Set cmd3 = CreateObject("ADODB.Command")
Set cmd3.ActiveConnection = c
cmd3.CommandText = "UPDATE tools SET note = ? WHERE id = ?"
cmd3.Parameters.Append cmd3.CreateParameter("n", 202, 1, 50, "updated")
cmd3.Parameters.Append cmd3.CreateParameter("i", 3, 1, 4, 1)
cmd3.Execute , , 128   ' adExecuteNoRecords
Set r = c.Execute("SELECT note FROM tools WHERE id = 1")
Check "parameterized UPDATE", r.Fields("note").Value = "updated", r.Fields("note").Value

lvl = c.BeginTrans
c.Execute "INSERT INTO tools VALUES (4, 'Temp', 1.0, NULL)"
c.RollbackTrans
Set r = c.Execute("SELECT count(*) AS n FROM tools")
Check "RollbackTrans", r.Fields("n").Value = 3, r.Fields("n").Value & " rows (level " & lvl & ")"
c.BeginTrans
c.Execute "INSERT INTO tools VALUES (4, 'Kept', 1.0, NULL)"
c.CommitTrans
Set r = c.Execute("SELECT count(*) AS n FROM tools")
Check "CommitTrans", r.Fields("n").Value = 4, r.Fields("n").Value & " rows"

' Cursor/lock combinations: ADO asks the provider for specific rowset properties and frees them on Close
For Each ct In Array(0, 1, 2, 3)
  For Each lt In Array(1, 2, 3, 4)
    For Each loc In Array(2, 3)
      Set r = CreateObject("ADODB.Recordset")
      r.CursorLocation = loc
      r.Open "SELECT id, name FROM tools", c, ct, lt, 1
      n = 0 : Do While Not r.EOF : n = n + 1 : r.MoveNext : If Err.Number <> 0 Or n > 100 Then Exit Do
      Loop
      r.Close
      Check "cursor " & ct & "/lock " & lt & "/loc " & loc & " open-read-close", n = 4, n & " rows"
      Set r = Nothing
    Next
  Next
Next

c.Close
WScript.Echo "== " & fails & " failed"
WScript.Quit fails
