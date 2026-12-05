// swopen: open files in an already running SOLIDWORKS (single-instance behaviour for file-manager double-clicks).
// Exit 3 when no SOLIDWORKS instance is running (the launcher then starts one).
using System; using System.IO; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
class SwOpen {
  [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
  [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  static int Main(string[] files) {
    SldWorks sw;
    try { sw = (SldWorks)System.Runtime.InteropServices.Marshal.GetActiveObject("SldWorks.Application"); } catch { return 3; }
    int rc = 0;
    foreach (var f in files) {
      var ext = Path.GetExtension(f).ToLowerInvariant();
      var t = ext == ".sldasm" ? swDocumentTypes_e.swDocASSEMBLY : ext == ".slddrw" ? swDocumentTypes_e.swDocDRAWING
            : ext == ".sldprt" ? swDocumentTypes_e.swDocPART : swDocumentTypes_e.swDocNONE;
      int e = 0, w = 0; ModelDoc2 d;
      if (t == swDocumentTypes_e.swDocNONE) d = (ModelDoc2)sw.LoadFile4(f, "", null, ref e);   // STEP, IGES, ... import
      else d = (ModelDoc2)sw.OpenDoc6(f, (int)t, (int)swOpenDocOptions_e.swOpenDocOptions_Silent, "", ref e, ref w);
      if (d == null) { Console.Error.WriteLine("could not open " + f + " (error " + e + ")"); rc = 1; continue; }
      sw.ActivateDoc3(d.GetTitle(), false, 0, ref e);
    }
    var frame = (Frame)sw.Frame();
    if (frame != null) { var h = new IntPtr(frame.GetHWndx64()); ShowWindow(h, 9 /* SW_RESTORE */); SetForegroundWindow(h); }
    return rc;
  }
}
