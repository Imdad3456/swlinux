// Export a part as PNG/JPG/BMP, save it (which stores the preview bitmap), and extract the stored preview.
using System; using System.Runtime.InteropServices; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
class X { static void Main() {
  var sw = (SldWorks)Marshal.GetActiveObject("SldWorks.Application");
  int e = 0, w = 0;
  var d = (ModelDoc2)sw.OpenDoc6(@"C:\swtests\block.SLDPRT", (int)swDocumentTypes_e.swDocPART, 1, "", ref e, ref w);
  Console.WriteLine("open " + (d != null));
  d.ShowNamedView2("*Isometric", 7); d.ViewZoomtofit2(); d.GraphicsRedraw2();
  foreach (var ext in new[] { "png", "jpg", "bmp" }) {
    string f = @"C:\swtests\exp." + ext;
    bool ok = d.Extension.SaveAs(f, 0, 1, null, ref e, ref w);
    Console.WriteLine("export " + ext + " " + ok + " err " + e);
  }
  bool s = d.Extension.SaveAs(@"C:\swtests\thumb.SLDPRT", 0, 1, null, ref e, ref w);
  Console.WriteLine("save copy " + s);
  bool p = sw.GetPreviewBitmapFile(@"C:\swtests\thumb.SLDPRT", "Default", @"C:\swtests\thumb-preview.bmp");
  Console.WriteLine("preview " + p);
} }
