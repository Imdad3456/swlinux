// Open block.SLDPRT, select one edge and start the Fillet command (PropertyManager stays open).
using System; using System.Runtime.InteropServices; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst; using SolidWorks.Interop.swcommands;
class F { static void Main() {
  var sw = (SldWorks)Marshal.GetActiveObject("SldWorks.Application");
  int e = 0, w = 0;
  var d = (ModelDoc2)sw.OpenDoc6(@"C:\swtests\block.SLDPRT", (int)swDocumentTypes_e.swDocPART, 1, "", ref e, ref w);
  Console.WriteLine("open " + (d != null));
  var body = (Body2)((object[])((PartDoc)d).GetBodies2((int)swBodyType_e.swSolidBody, true))[0];
  var edge = (Entity)((object[])body.GetEdges())[0];
  Console.WriteLine("select " + edge.Select4(false, null));
  Console.WriteLine("fillet command " + sw.RunCommand((int)swCommands_e.swCommands_Fillet, ""));
} }
