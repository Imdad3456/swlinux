// Repro: open a part, then load the SOLIDWORKS CAM add-in (as Tools > Add-Ins does with a document open).
using System; using System.Runtime.InteropServices; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
class C { static void Main(string[] a) {
  var sw = (SldWorks)Marshal.GetActiveObject("SldWorks.Application");
  int e = 0, w = 0;
  if (a.Length == 0 || a[0] != "--nodoc") {
    var d = (ModelDoc2)sw.OpenDoc6(@"C:\swtests\block.SLDPRT", (int)swDocumentTypes_e.swDocPART, 1, "", ref e, ref w);
    Console.WriteLine("open " + (d != null));
  }
  Console.WriteLine("loading CAM..."); Console.Out.Flush();
  int st = sw.LoadAddIn(@"C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS CAM\cwaddinu.dll");
  Console.WriteLine("load " + st);
} }
