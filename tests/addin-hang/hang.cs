// Load one add-in (or none), then open/rebuild/close a part and an assembly; print timings.
// Usage: hang.exe [addin.dll]
using System; using System.Diagnostics; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
class H { static void Main(string[] a) {
  var sw = (SldWorks)Activator.CreateInstance(Type.GetTypeFromProgID("SldWorks.Application"));
  foreach (var x in a) { sw.UnloadAddIn(x); int st = sw.LoadAddIn(x); if (st == -1) st = sw.LoadAddIn(x); Console.WriteLine("load " + st + " " + x.Substring(x.LastIndexOf('\\') + 1)); }
  foreach (var f in new[] { @"C:\swtests\block.SLDPRT", @"C:\swtests\assy.SLDASM" }) {
    var t = Stopwatch.StartNew(); int e = 0, w = 0;
    var ty = f.EndsWith("ASM") ? swDocumentTypes_e.swDocASSEMBLY : swDocumentTypes_e.swDocPART;
    var d = (ModelDoc2)sw.OpenDoc6(f, (int)ty, 1, "", ref e, ref w);
    Console.WriteLine("open " + f.Substring(11) + " " + (d != null) + " " + t.ElapsedMilliseconds + " ms");
    if (d != null) { d.ForceRebuild3(false); sw.CloseDoc(d.GetTitle()); Console.WriteLine("  rebuild+close " + t.ElapsedMilliseconds + " ms"); }
  } } }
