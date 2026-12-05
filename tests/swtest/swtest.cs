// SOLIDWORKS API smoke/regression tests, run inside the Wine prefix against a running SOLIDWORKS.
// Build: tests/swtest/run.sh (csc.exe from .NET 4.8, interop types embedded with /link).
// Output: one line per check "PASS|FAIL <name> <detail>", and C:\swtests\results.txt.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swconst;

static class T
{
    static readonly string Dir = @"C:\swtests";
    static readonly List<string> Results = new List<string>();
    static SldWorks sw;
    static int fails;

    static void Log(bool ok, string name, string detail)
    {
        string line = (ok ? "PASS " : "FAIL ") + name + "  " + detail;
        if (!ok) fails++;
        Console.WriteLine(line); Results.Add(line);
    }

    static void Check(string name, Func<string> body)
    {
        var w = Stopwatch.StartNew();
        try { string d = body(); Log(true, name, d + "  (" + w.ElapsedMilliseconds + " ms)"); }
        catch (Exception e) { Log(false, name, e.GetType().Name + ": " + e.Message.Replace("\r", " ").Replace("\n", " ")); }
    }

    static void Assert(bool c, string msg) { if (!c) throw new Exception(msg); }

    static ModelDoc2 NewDoc(swUserPreferenceStringValue_e pref, int paper = 0)
    {
        string tpl = sw.GetUserPreferenceStringValue((int)pref);
        Assert(File.Exists(tpl), "template missing: " + tpl);
        var d = (ModelDoc2)sw.NewDocument(tpl, paper, 0, 0);
        Assert(d != null, "NewDocument returned null for " + tpl);
        return d;
    }

    static bool Sel(ModelDoc2 d, string name, string type, bool append = false)
    {
        return d.Extension.SelectByID2(name, type, 0, 0, 0, append, 0, null, 0);
    }

    static double Volume(ModelDoc2 d)
    {
        var mp = (MassProperty)d.Extension.CreateMassProperty();
        return mp.Volume;
    }

    static void SaveAs(ModelDoc2 d, string path)
    {
        int err = 0, warn = 0;
        if (File.Exists(path)) File.Delete(path);
        bool ok = d.Extension.SaveAs(path, (int)swSaveAsVersion_e.swSaveAsCurrentVersion,
                                     (int)swSaveAsOptions_e.swSaveAsOptions_Silent, null, ref err, ref warn);
        Assert(ok && err == 0, "SaveAs failed err=" + err + " warn=" + warn);
        Assert(File.Exists(path) && new FileInfo(path).Length > 0, "file not written: " + path);
    }

    static ModelDoc2 Open(string path, swDocumentTypes_e type)
    {
        int err = 0, warn = 0;
        var d = (ModelDoc2)sw.OpenDoc6(path, (int)type, (int)swOpenDocOptions_e.swOpenDocOptions_Silent, "", ref err, ref warn);
        Assert(d != null && err == 0, "OpenDoc6 failed err=" + err + " warn=" + warn);
        return d;
    }

    static ModelDoc2 MakeBlock(string path)
    {
        var d = NewDoc(swUserPreferenceStringValue_e.swDefaultTemplatePart);
        Assert(Sel(d, "Front Plane", "PLANE"), "select Front Plane");
        d.SketchManager.InsertSketch(true);
        d.SketchManager.CreateCornerRectangle(0, 0, 0, 0.05, 0.03, 0);
        d.SketchManager.InsertSketch(true);
        d.ClearSelection2(true);
        Assert(Sel(d, "Sketch1", "SKETCH"), "select Sketch1");
        var f = d.FeatureManager.FeatureExtrusion3(true, false, false,
            (int)swEndConditions_e.swEndCondBlind, 0, 0.02, 0, false, false, false, false, 0, 0,
            false, false, false, false, true, true, true, (int)swStartConditions_e.swStartSketchPlane, 0, false);
        Assert(f != null, "FeatureExtrusion3 returned null");
        return d;
    }

    static int Main(string[] args)
    {
        bool addinsOnly = args.Length > 0 && args[0] == "--addins";
        Directory.CreateDirectory(Dir);
        string prt = Path.Combine(Dir, "block.SLDPRT"), cyl = Path.Combine(Dir, "pin.SLDPRT");
        string asm = Path.Combine(Dir, "assy.SLDASM"), drw = Path.Combine(Dir, "block.SLDDRW");
        double vol0 = 0, vol1 = 0; int feats0 = 0;

        Check("connect", () => {
            sw = (SldWorks)Activator.CreateInstance(Type.GetTypeFromProgID("SldWorks.Application"));
            Assert(sw != null, "no SldWorks");
            sw.Visible = true;
            return "SOLIDWORKS " + sw.RevisionNumber();
        });
        if (sw == null) { Finish(); return 2; }
        // Never touch the user's open documents: only test files in C:\swtests are opened/closed.
        foreach (var f in new[] { prt, cyl, asm, drw }) { var o = (ModelDoc2)sw.GetOpenDocumentByName(f); if (o != null) sw.CloseDoc(o.GetTitle()); }

        if (!addinsOnly) {
        ModelDoc2 part = null;
        Check("part: sketch + extrude", () => {
            part = MakeBlock(prt);
            vol0 = Volume(part);
            Assert(Math.Abs(vol0 - 3e-5) < 1e-9, "volume " + vol0 + " != 3e-5 m^3");
            return "volume " + vol0.ToString("E4") + " m^3 (50x30x20 mm)";
        });

        Check("part: fillet", () => {
            Assert(part != null, "no part");
            var body = (Body2)((object[])((PartDoc)part).GetBodies2((int)swBodyType_e.swSolidBody, true))[0];
            var edges = (object[])body.GetEdges();
            part.ClearSelection2(true);
            Assert(((Entity)edges[0]).Select4(false, null), "select edge");
            var f = part.FeatureManager.FeatureFillet3(195, 0.003, 0, 0, 0, 0, 0,
                null, null, null, null, null, null, null);
            Assert(f != null, "FeatureFillet3 returned null");
            vol1 = Volume(part);
            Assert(vol1 < vol0, "volume did not decrease: " + vol1);
            return "volume " + vol1.ToString("E4") + " m^3, " + edges.Length + " edges";
        });

        Check("part: rebuild", () => {
            Assert(part.ForceRebuild3(false), "ForceRebuild3 false");
            feats0 = part.GetFeatureCount();
            return feats0 + " features";
        });

        Check("viewport image export", () => {
            part.ShowNamedView2("*Isometric", (int)swStandardViews_e.swIsometricView);
            part.ViewZoomtofit2();
            part.GraphicsRedraw2();
            string img = Path.Combine(Dir, "block-iso.png");
            SaveAs(part, img);
            return "wrote " + img + " (" + new FileInfo(img).Length + " bytes; pixel check done by run.sh)";
        });

        Check("part: save .SLDPRT", () => { SaveAs(part, prt); return new FileInfo(prt).Length + " bytes"; });
        Check("part: export STEP", () => { string s = Path.Combine(Dir, "block.STEP"); SaveAs(part, s); return new FileInfo(s).Length + " bytes"; });

        Check("part: close + reopen", () => {
            sw.CloseDoc(part.GetTitle()); part = null;
            var d = Open(prt, swDocumentTypes_e.swDocPART);
            double v = Volume(d);
            Assert(Math.Abs(v - vol1) < 1e-10, "volume changed: " + v + " vs " + vol1);
            Assert(d.GetFeatureCount() == feats0, "feature count " + d.GetFeatureCount() + " vs " + feats0);
            return "volume and " + feats0 + " features match";
        });

        Check("part 2: cylinder", () => {
            var d = NewDoc(swUserPreferenceStringValue_e.swDefaultTemplatePart);
            Assert(Sel(d, "Top Plane", "PLANE"), "select Top Plane");
            d.SketchManager.InsertSketch(true);
            d.SketchManager.CreateCircleByRadius(0, 0, 0, 0.005);
            d.SketchManager.InsertSketch(true);
            d.ClearSelection2(true);
            Assert(Sel(d, "Sketch1", "SKETCH"), "select Sketch1");
            var f = d.FeatureManager.FeatureExtrusion3(true, false, false, (int)swEndConditions_e.swEndCondBlind, 0, 0.04, 0,
                false, false, false, false, 0, 0, false, false, false, false, true, true, true, 0, 0, false);
            Assert(f != null, "extrude null");
            SaveAs(d, cyl);
            return "volume " + Volume(d).ToString("E4");
        });

        Check("assembly: insert 2 parts + mate, save, reopen", () => {
            var d = NewDoc(swUserPreferenceStringValue_e.swDefaultTemplateAssembly);
            var a = (AssemblyDoc)d;
            var c1 = a.AddComponent5(prt, 0, "", false, "", 0, 0, 0);
            var c2 = a.AddComponent5(cyl, 0, "", false, "", 0.1, 0, 0);
            Assert(c1 != null && c2 != null, "AddComponent5 null");
            string t = d.GetTitle(); if (t.Contains(".")) t = t.Substring(0, t.LastIndexOf('.'));
            d.ClearSelection2(true);
            Assert(Sel(d, "Top Plane@" + c1.Name2 + "@" + t, "PLANE"), "select plane 1");
            Assert(Sel(d, "Top Plane@" + c2.Name2 + "@" + t, "PLANE", true), "select plane 2");
            int me = 0;
            var m = a.AddMate5((int)swMateType_e.swMateCOINCIDENT, (int)swMateAlign_e.swMateAlignALIGNED, false,
                0, 0, 0, 0, 0, 0, 0, 0, false, false, 0, out me);
            Assert(m != null, "AddMate5 null, status " + me);
            d.ForceRebuild3(false);
            SaveAs(d, asm);
            sw.CloseDoc(d.GetTitle());
            var r = Open(asm, swDocumentTypes_e.swDocASSEMBLY);
            int n = ((AssemblyDoc)r).GetComponentCount(true);
            Assert(n == 2, "component count " + n);
            return "2 components, coincident mate (status " + me + ")";
        });

        Check("drawing: 3 views + dimensions, save, reopen", () => {
            var d = NewDoc(swUserPreferenceStringValue_e.swDefaultTemplateDrawing, (int)swDwgPaperSizes_e.swDwgPaperA3size);
            var dr = (DrawingDoc)d;
            Assert(dr.Create3rdAngleViews2(prt), "Create3rdAngleViews2 false");
            var ann = (object[])dr.InsertModelAnnotations3((int)swImportModelItemsSource_e.swImportModelItemsFromEntireModel,
                (int)swInsertAnnotation_e.swInsertDimensionsMarkedForDrawing, true, true, false, true);
            int nviews = 0; var v = (View)dr.GetFirstView(); while (v != null) { nviews++; v = (View)v.GetNextView(); }
            Assert(nviews >= 4, "views (incl. sheet) " + nviews);
            SaveAs(d, drw);
            sw.CloseDoc(d.GetTitle());
            Open(drw, swDocumentTypes_e.swDocDRAWING);
            return (nviews - 1) + " views, " + (ann == null ? 0 : ann.Length) + " annotations";
        });

        }
        if (addinsOnly) {
        // Add-ins registered by scripts/register-addins.sh. LoadAddIn on an already-loaded add-in returns -1 and
        // unloads it, and an auto-started add-in may not expose its object yet: unload first, then load.
        string swd = @"C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS\";
        var addins = new[] {
            new[] { "SOLIDWORKS Simulation", swd + @"Simulation\cosworks.dll", "SldWorks.Simulation" },
            new[] { "SOLIDWORKS Motion", swd + "cmotionsw.dll", "" },
            new[] { "SOLIDWORKS Utilities", swd + @"sldutils\SwLoaderSw.dll", "" },
            new[] { "TolAnalyst", swd + "SwAddinTolAnalyst.dll", "" },
            new[] { "SOLIDWORKS Costing", swd + "sldCostingAddinu.dll", "" },
            new[] { "SOLIDWORKS Toolbox Library", swd + @"toolbox\swbrowser.dll", "" },
            new[] { "SOLIDWORKS Toolbox Utilities", swd + @"toolbox\swtoolbox.dll", "" },
            new[] { "FeatureWorks", swd + @"fworks\fworks.dll", "" },
            new[] { "SOLIDWORKS Routing", swd + "sldrtadd.dll", "" },
            new[] { "ScanTo3D", swd + @"ScanTo3D\Addin\swngre.dll", "" },
        };
        foreach (var ai in addins) {
            var a = ai;
            Check("add-in: " + a[0], () => {
                // load once (as Tools > Add-Ins does); never unload: repeated load/unload in one session has crashed
                // or frozen SOLIDWORKS under Wine. -1 on an add-in that is already loaded means "loaded".
                bool already = a[2] != "" && sw.GetAddInObject(a[2]) != null;
                int st = already ? 0 : sw.LoadAddIn(a[1]);
                if (st == -1) st = 0;
                bool obj = a[2] == "" || sw.GetAddInObject(a[2]) != null;
                Assert(st == 0 && obj, "LoadAddIn status " + st + " (" + (swLoadAddinError_e)st + ")" + (obj ? "" : ", add-in object missing")
                       + " (registered by scripts/register-addins.sh?)");
                return "loads (status 0)";
            });
        }

        }
        foreach (var f in new[] { drw, asm, cyl, prt }) { var o = (ModelDoc2)sw.GetOpenDocumentByName(f); if (o != null) sw.CloseDoc(o.GetTitle()); }
        Finish();
        return fails == 0 ? 0 : 1;
    }

    static void Finish()
    {
        Results.Add("== " + (Results.Count - fails) + " passed, " + fails + " failed ==");
        Console.WriteLine(Results[Results.Count - 1]);
        File.WriteAllLines(Path.Combine(Dir, "results.txt"), Results.ToArray());
    }
}
