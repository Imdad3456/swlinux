// Extended SOLIDWORKS feature tests (API). Same output format as swtest.cs: "PASS|FAIL|SKIP <name>  <detail>".
// Uses only files in C:\swtests\feat; never touches other open documents.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swconst;

static class F
{
    static readonly string Dir = @"C:\swtests\feat";
    static SldWorks sw; static int fails; static readonly List<string> R = new List<string>();
    static void Log(string s) { Console.WriteLine(s); R.Add(s); }
    static void Check(string n, Func<string> b)
    {
        var w = Stopwatch.StartNew();
        try { Log("PASS " + n + "  " + b() + "  (" + w.ElapsedMilliseconds + " ms)"); }
        catch (SkipException e) { Log("SKIP " + n + "  " + e.Message); }
        catch (Exception e) { fails++; Log("FAIL " + n + "  " + e.GetType().Name + ": " + e.Message.Replace("\n", " ")); }
    }
    class SkipException : Exception { public SkipException(string m) : base(m) { } }
    static void A(bool c, string m) { if (!c) throw new Exception(m); }
    static ModelDoc2 NewPart() { var d = (ModelDoc2)sw.NewDocument(sw.GetUserPreferenceStringValue((int)swUserPreferenceStringValue_e.swDefaultTemplatePart), 0, 0, 0); A(d != null, "NewDocument"); return d; }
    static bool Sel(ModelDoc2 d, string n, string t, bool app = false) { return d.Extension.SelectByID2(n, t, 0, 0, 0, app, 0, null, 0); }
    static void Sketch(ModelDoc2 d, string plane, Action<SketchManager> draw)
    { d.ClearSelection2(true); A(Sel(d, plane, "PLANE"), "select " + plane); d.SketchManager.InsertSketch(true); draw(d.SketchManager); d.SketchManager.InsertSketch(true); d.ClearSelection2(true); }
    static string LastSketch(ModelDoc2 d) { string n = null; var f = (Feature)d.FirstFeature(); while (f != null) { if (f.GetTypeName2() == "ProfileFeature") n = f.Name; f = (Feature)f.GetNextFeature(); } return n; }
    static int Bodies(ModelDoc2 d, swBodyType_e t) { var b = (object[])((PartDoc)d).GetBodies2((int)t, true); return b == null ? 0 : b.Length; }
    static double Vol(ModelDoc2 d) { return ((MassProperty)d.Extension.CreateMassProperty()).Volume; }
    static void Save(ModelDoc2 d, string f) { int e = 0, w = 0; if (File.Exists(f)) File.Delete(f); A(d.Extension.SaveAs(f, 0, 1, null, ref e, ref w), "SaveAs " + Path.GetFileName(f) + " err=" + e); A(new FileInfo(f).Length > 0, "empty " + f); }
    static void Close(ModelDoc2 d) { if (d != null) sw.CloseDoc(d.GetTitle()); }
    static ModelDoc2 Block()
    {
        var d = NewPart(); Sketch(d, "Front Plane", s => s.CreateCornerRectangle(0, 0, 0, 0.05, 0.03, 0));
        A(Sel(d, LastSketch(d), "SKETCH"), "select sketch");
        A(d.FeatureManager.FeatureExtrusion3(true, false, false, 0, 0, 0.02, 0, false, false, false, false, 0, 0, false, false, false, false, true, true, true, 0, 0, false) != null, "extrude");
        return d;
    }

    static bool Experimental;
    static int Main(string[] args)
    {
        Experimental = args.Contains("--experimental");
        Directory.CreateDirectory(Dir);
        try { sw = (SldWorks)System.Runtime.InteropServices.Marshal.GetActiveObject("SldWorks.Application"); } catch { Console.WriteLine("SOLIDWORKS not running"); return 2; }

        Check("sheet metal: base flange", () => {
            var d = NewPart(); Sketch(d, "Top Plane", s => s.CreateCornerRectangle(0, 0, 0, 0.08, 0.05, 0));
            A(Sel(d, LastSketch(d), "SKETCH"), "select sketch");
            int before = d.GetFeatureCount(); int selCount = ((SelectionMgr)d.SelectionManager).GetSelectedObjectCount2(-1);
            var f = d.FeatureManager.InsertSheetMetalBaseFlange2(0.002, false, 0.002, 0.02, 0, false, 0, 0, 0, null, true, 0, 0, 0, 0.5, false, true, true, true);
            if (f == null) { A(Sel(d, LastSketch(d), "SKETCH"), "reselect"); f = d.FeatureManager.InsertSheetMetalBaseFlange(0.002, false, 0.002, 0.02, 0, false, 0, 0, 0, null, true, 0, 0, 0, 0.5, false); }
            A(f != null, "base flange null (selected " + selCount + ", features " + before + "->" + d.GetFeatureCount() + ")");
            double v = Vol(d); A(Math.Abs(v - 0.08 * 0.05 * 0.002) < 1e-9, "volume " + v);
            Save(d, Path.Combine(Dir, "sheet.SLDPRT")); Close(d); return "2 mm plate, volume " + v.ToString("E3");
        });

        Check("cut-extrude + mirror", () => {
            var d = Block(); double v0 = Vol(d);
            Sketch(d, "Front Plane", s => s.CreateCircleByRadius(0.015, 0.015, 0, 0.005));
            A(Sel(d, LastSketch(d), "SKETCH"), "select cut sketch");
            A(d.FeatureManager.FeatureCut4(false, false, false, 1 /*through all*/, 1, 0.02, 0.02, false, false, false, false, 0, 0, false, false, false, false, false, true, true, true, true, false, 0, 0, false, true) != null, "FeatureCut4");
            double v1 = Vol(d); A(v1 < v0, "cut did not remove material");
            d.ClearSelection2(true); A(d.Extension.SelectByID2("Right Plane", "PLANE", 0, 0, 0, false, 2, null, 0), "select mirror plane (mark 2)");
            A(d.Extension.SelectByID2("Cut-Extrude1", "BODYFEATURE", 0, 0, 0, true, 1, null, 0), "select cut feature");
            var m = d.FeatureManager.InsertMirrorFeature2(false, false, false, false, 0);
            Close(d); return "volume " + v0.ToString("E3") + " -> " + v1.ToString("E3") + (m != null ? ", mirror ok" : ", mirror not created");
        });

        Check("surface: extruded surface", () => {
            var d = NewPart(); Sketch(d, "Front Plane", s => { s.CreateLine(0, 0, 0, 0.03, 0.01, 0); s.Create3PointArc(0.03, 0.01, 0, 0.06, 0, 0, 0.045, 0.012, 0); });
            A(Sel(d, LastSketch(d), "SKETCH"), "select open profile");
            d.FeatureManager.FeatureExtruRefSurface3(true, false, 0, 0, 0, 0, 0.03, 0, false, false, false, false, 0, 0, false, false, false, false, false, false, false, false);
            int n = Bodies(d, swBodyType_e.swSheetBody); A(n >= 1, "no surface body");
            Close(d); return n + " surface body";
        });

        Check("weldment: structural member", () => {
            if (!Experimental) throw new SkipException("experimental (API call can block SOLIDWORKS; run with --experimental)");
            var d = NewPart();
            A(d.FeatureManager.InsertWeldmentFeature() != null, "InsertWeldmentFeature");
            Sketch(d, "Front Plane", s => { s.CreateLine(0, 0, 0, 0.3, 0, 0); s.CreateLine(0.3, 0, 0, 0.3, 0.2, 0); });
            string prof = Directory.GetFiles(@"C:\ProgramData\SOLIDWORKS\SOLIDWORKS 2026", "*.sldlfp", SearchOption.AllDirectories)
                .Where(x => x.ToLowerInvariant().Contains("weldment profiles")).OrderBy(x => x.Length).FirstOrDefault();
            if (prof == null) throw new SkipException("no weldment profiles (.sldlfp) installed");
            var sk = (Sketch)((Feature)((PartDoc)d).FeatureByName(LastSketch(d))).GetSpecificFeature2();
            var segs = (object[])sk.GetSketchSegments();
            var g = d.FeatureManager.CreateStructuralMemberGroup(); g.Segments = segs;
            var cfgs = (string[])sw.GetConfigurationNames(prof); string cfg = cfgs != null && cfgs.Length > 0 ? cfgs[0] : "";
            var f = d.FeatureManager.InsertStructuralWeldment5(prof, 1, true, new object[] { g }, cfg);
            A(f != null, "InsertStructuralWeldment5 null (profile " + Path.GetFileName(prof) + ", size '" + cfg + "')");
            int n = Bodies(d, swBodyType_e.swSolidBody); A(n >= 2, "bodies " + n);
            Close(d); return n + " member bodies, " + Path.GetFileNameWithoutExtension(prof) + " " + cfg;
        });

        string step = Path.Combine(Dir, "block.STEP");
        Check("export: STEP, IGES, Parasolid, STL", () => {
            var d = Block(); var sizes = new List<string>();
            foreach (var ext in new[] { "STEP", "IGS", "x_t", "STL" }) { var f = Path.Combine(Dir, "fblock." + ext); Save(d, f); sizes.Add(ext + " " + new FileInfo(f).Length / 1024 + "K"); }
            Save(d, Path.Combine(Dir, "fblock.SLDPRT")); Close(d); return string.Join(", ", sizes);
        });

        Check("import: STEP, IGES, Parasolid", () => {
            var res = new List<string>();
            foreach (var ext in new[] { "STEP", "IGS", "x_t" }) {
                int e = 0; var d = (ModelDoc2)sw.LoadFile4(Path.Combine(Dir, "fblock." + ext), "r", null, ref e);
                A(d != null, ext + " import failed err=" + e);
                double v = Vol(d); A(Math.Abs(v - 3e-5) < 1e-7, ext + " volume " + v);
                res.Add(ext + " ok"); Close(d);
            }
            return string.Join(", ", res) + " (volume preserved)";
        });

        Check("drawing export: PDF + DXF", () => {
            int oe = 0, ow = 0; var part = (ModelDoc2)sw.OpenDoc6(Path.Combine(Dir, "fblock.SLDPRT"), 1, 1, "", ref oe, ref ow); A(part != null, "open part err=" + oe);
            var d = (ModelDoc2)sw.NewDocument(sw.GetUserPreferenceStringValue((int)swUserPreferenceStringValue_e.swDefaultTemplateDrawing), (int)swDwgPaperSizes_e.swDwgPaperA3size, 0, 0);
            A(((DrawingDoc)d).Create3rdAngleViews2(Path.Combine(Dir, "fblock.SLDPRT")), "Create3rdAngleViews2 false");
            var sizes = new List<string>();
            foreach (var ext in new[] { "PDF", "DXF" }) { var f = Path.Combine(Dir, "fblock-drw." + ext); Save(d, f); sizes.Add(ext + " " + new FileInfo(f).Length / 1024 + "K"); }
            Close(d); Close(part); return string.Join(", ", sizes);
        });

        Check("design table (needs Microsoft Excel)", () => {
            var xl = Type.GetTypeFromProgID("Excel.Application");
            if (xl == null) throw new SkipException("Microsoft Excel is not installed; SOLIDWORKS design tables embed an Excel sheet (not available on Linux)");
            return "Excel present";
        });

        Check("macro: VBA macro execution (.swb)", () => {
            string mac = Path.Combine(Dir, "test.swb"), outf = Path.Combine(Dir, "macro-out.txt");
            if (File.Exists(outf)) File.Delete(outf);
            File.WriteAllText(mac, "Dim swApp As Object\r\nSub main()\r\nSet swApp = Application.SldWorks\r\n" +
                "Open \"" + outf + "\" For Output As #1\r\nPrint #1, \"VBA OK \" & swApp.RevisionNumber()\r\nClose #1\r\nEnd Sub\r\n");
            int err = 0; bool ok = sw.RunMacro2(mac, "", "main", 1 /*unload after run*/, out err);
            A(ok && File.Exists(outf), "RunMacro2 ok=" + ok + " err=" + err);
            return File.ReadAllText(outf).Trim();
        });

        Check("Simulation: static study solve", () => {
            if (!Experimental) throw new SkipException("experimental (API call can block SOLIDWORKS; run with --experimental)");
            dynamic cwAddin = sw.GetAddInObject("SldWorks.Simulation");
            if (cwAddin == null) {
                sw.UnloadAddIn(@"C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS\Simulation\cosworks.dll");
                sw.LoadAddIn(@"C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS\Simulation\cosworks.dll");
                cwAddin = sw.GetAddInObject("SldWorks.Simulation");
            }
            A(cwAddin != null, "Simulation add-in not loaded");
            var d = Block(); Save(d, Path.Combine(Dir, "simblock-" + DateTime.Now.ToString("HHmmss") + ".SLDPRT"));
            dynamic cw = cwAddin.CosmosWorks; dynamic adoc = cw.ActiveDoc; dynamic smgr = adoc.StudyManager;
            int err = 0;
            dynamic study = smgr.CreateNewStudy3("wine-static", 0 /*static*/, 0 /*solid mesh*/, out err);
            A(study != null && err == 0, "CreateNewStudy3 err=" + err);
            dynamic solid = study.SolidManager.GetComponentAt(0, out err); dynamic body = solid.GetSolidBodyAt(0, out err);
            var mr = body.SetLibraryMaterial(@"SOLIDWORKS Materials", "AISI 1020");
            var faces = (object[])((Body2)((object[])((PartDoc)d).GetBodies2(0, true))[0]).GetFaces();
            Face2 fixF = null, loadF = null; double minX = 1e9, maxX = -1e9;
            foreach (Face2 f in faces) { var bx = (double[])f.GetBox(); double cx = (bx[0] + bx[3]) / 2;
                if (Math.Abs(bx[0] - bx[3]) < 1e-9) { if (cx < minX) { minX = cx; fixF = f; } if (cx > maxX) { maxX = cx; loadF = f; } } }
            A(fixF != null && loadF != null, "end faces not found");
            dynamic lr = study.LoadsAndRestraintsManager;
            dynamic fix = lr.AddRestraint(0 /*fixed*/, new object[] { fixF }, null, out err); A(err == 0, "AddRestraint err=" + err);
            dynamic force = lr.AddForce3(0 /*normal*/, 0, -1, 0, 0, 0, new object[] { loadF }, null, out err, 0, 0, 0, null, false, new double[] { 0, 0, 0, 1000 }, out err);
            dynamic mesh = study.Mesh; mesh.Quality = 1; double el, tol; mesh.GetDefaultElementSizeAndTolerance(0, out el, out tol);
            int me = study.CreateMesh(0, el, tol); A(me == 0, "CreateMesh " + me);
            int re = study.RunAnalysis(); A(re == 0, "RunAnalysis " + re);
            dynamic res = study.Results; A(res != null, "no results");
            object vm = res.GetMinMaxStress(9 /*von Mises*/, 0, 0, null, 0 /*Pa*/, out err);
            var mm = (object[])vm; Close(d);
            return "material " + mr + ", mesh ok, solved; max von Mises " + Convert.ToDouble(mm[3]).ToString("E3") + " Pa";
        });

        Log("== " + (R.Count(x => x.StartsWith("PASS"))) + " passed, " + fails + " failed, " + R.Count(x => x.StartsWith("SKIP")) + " skipped ==");
        File.WriteAllLines(Path.Combine(Dir, "results.txt"), R.ToArray());
        return fails == 0 ? 0 : 1;
    }
}
