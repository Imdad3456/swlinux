// SOLIDWORKS performance benchmark (API-driven). Prints "METRIC <name> <value> <unit>" lines.
// Needs C:\swtests\block.SLDPRT and pin.SLDPRT (created by tests/swtest). Builds a 100-component assembly once.
using System;
using System.Diagnostics;
using System.IO;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swconst;

static class B
{
    static SldWorks sw;
    static void M(string n, double v, string u) { Console.WriteLine("METRIC " + n + " " + v.ToString("0.###", System.Globalization.CultureInfo.InvariantCulture) + " " + u); }
    static ModelDoc2 Open(string f, swDocumentTypes_e t)
    {
        int e = 0, w = 0;
        var d = (ModelDoc2)sw.OpenDoc6(f, (int)t, (int)swOpenDocOptions_e.swOpenDocOptions_Silent, "", ref e, ref w);
        if (d == null) throw new Exception("open failed " + f + " err=" + e);
        return d;
    }
    static double Fps(ModelDoc2 d, int frames)
    {
        var v = (ModelView)d.ActiveView;
        d.ShowNamedView2("*Isometric", (int)swStandardViews_e.swIsometricView); d.ViewZoomtofit2(); d.GraphicsRedraw2();
        var t = Stopwatch.StartNew();
        for (int i = 0; i < frames; i++) { v.RotateAboutCenter(Math.PI / 90, 0); v.GraphicsRedraw(null); }
        return frames / t.Elapsed.TotalSeconds;
    }

    static SldWorks Attach()
    {   // never launches SOLIDWORKS: only attaches to an instance registered in the Running Object Table
        try { return (SldWorks)System.Runtime.InteropServices.Marshal.GetActiveObject("SldWorks.Application"); }
        catch { return null; }
    }
    static int Main(string[] args)
    {
        if (args.Length > 0 && args[0] == "--ping") { var s0 = Attach(); return s0 != null && s0.RevisionNumber() != null ? 0 : 1; }
        string dir = @"C:\swtests", prt = Path.Combine(dir, "block.SLDPRT"), pin = Path.Combine(dir, "pin.SLDPRT"),
               big = Path.Combine(dir, "grid100.SLDASM");
        var t0 = Stopwatch.StartNew();
        sw = Attach(); if (sw == null) { Console.WriteLine("SOLIDWORKS not running"); return 2; }
        M("api_connect", t0.ElapsedMilliseconds, "ms");
        foreach (var f in new[] { big, prt, pin }) { var o = (ModelDoc2)sw.GetOpenDocumentByName(f); if (o != null) sw.CloseDoc(o.GetTitle()); }

        var t = Stopwatch.StartNew(); var p = Open(prt, swDocumentTypes_e.swDocPART); M("part_open", t.ElapsedMilliseconds, "ms");
        t.Restart(); for (int i = 0; i < 20; i++) p.ForceRebuild3(false); M("part_rebuild_avg", t.ElapsedMilliseconds / 20.0, "ms");
        M("part_fps", Fps(p, 180), "fps");
        sw.CloseDoc(p.GetTitle());

        if (!File.Exists(big))
        {
            string tpl = sw.GetUserPreferenceStringValue((int)swUserPreferenceStringValue_e.swDefaultTemplateAssembly);
            var a = (ModelDoc2)sw.NewDocument(tpl, 0, 0, 0); var ad = (AssemblyDoc)a;
            Open(prt, swDocumentTypes_e.swDocPART); Open(pin, swDocumentTypes_e.swDocPART);
            sw.ActivateDoc3(a.GetTitle(), false, 0, 0);
            for (int i = 0; i < 100; i++) ad.AddComponent5(i % 2 == 0 ? prt : pin, 0, "", false, "", (i % 10) * 0.07, (i / 10) * 0.05, 0);
            int e = 0, w = 0; a.Extension.SaveAs(big, 0, 1, null, ref e, ref w);
            sw.CloseAllDocuments(true);
        }
        t.Restart(); var g = Open(big, swDocumentTypes_e.swDocASSEMBLY); M("asm100_open", t.ElapsedMilliseconds, "ms");
        M("asm100_components", ((AssemblyDoc)g).GetComponentCount(false), "count");
        t.Restart(); g.ForceRebuild3(false); M("asm100_rebuild", t.ElapsedMilliseconds, "ms");
        M("asm100_fps", Fps(g, 90), "fps");
        sw.CloseDoc(g.GetTitle());
        M("total", t0.ElapsedMilliseconds / 1000.0, "s");
        return 0;
    }
}
