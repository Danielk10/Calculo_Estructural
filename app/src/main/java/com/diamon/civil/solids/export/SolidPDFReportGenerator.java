package com.diamon.civil.solids.export;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.pdf.PdfDocument;
import android.util.Log;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.text.SimpleDateFormat;
import com.diamon.civil.solids.engine.SolidResults;
import com.diamon.civil.solids.engine.SolidResults.DispEntry;
import com.diamon.civil.solids.engine.SolidResults.StressEntry;
import java.util.Date;
import java.util.List;
import java.util.Locale;

public class SolidPDFReportGenerator {
    private static final String TAG = "SolidPDFReportGenerator";

    // A4 dimensions in PostScript points (72 dpi)
    private static final int PAGE_WIDTH = 595;
    private static final int PAGE_HEIGHT = 842;
    private static final float MARGIN_LEFT = 40f;
    private static final float MARGIN_RIGHT = 40f;
    private static final float MARGIN_TOP = 50f;
    private static final float MARGIN_BOTTOM = 50f;
    private static final float USABLE_WIDTH = PAGE_WIDTH - MARGIN_LEFT - MARGIN_RIGHT; // 515f

    private final Paint titlePaint;
    private final Paint headerPaint;
    private final Paint subHeaderPaint;
    private final Paint bodyPaint;
    private final Paint tablePaint;
    private final Paint tableHeaderPaint;
    private final Paint linePaint;
    private final Paint footerPaint;

    private int pageNumber = 0;

    public SolidPDFReportGenerator() {
        titlePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        titlePaint.setColor(Color.BLACK);
        titlePaint.setTextSize(18f);
        titlePaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));

        headerPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        headerPaint.setColor(Color.parseColor("#1A237E")); // Dark blue
        headerPaint.setTextSize(13f);
        headerPaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));

        subHeaderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        subHeaderPaint.setColor(Color.parseColor("#303F9F"));
        subHeaderPaint.setTextSize(11f);
        subHeaderPaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));

        bodyPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        bodyPaint.setColor(Color.DKGRAY);
        bodyPaint.setTextSize(9.5f);
        bodyPaint.setTypeface(Typeface.create(Typeface.MONOSPACE, Typeface.NORMAL));

        tablePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        tablePaint.setColor(Color.BLACK);
        tablePaint.setTextSize(8.5f);
        tablePaint.setTypeface(Typeface.create(Typeface.MONOSPACE, Typeface.NORMAL));

        tableHeaderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        tableHeaderPaint.setColor(Color.WHITE);
        tableHeaderPaint.setTextSize(8.5f);
        tableHeaderPaint.setTypeface(Typeface.create(Typeface.MONOSPACE, Typeface.BOLD));

        linePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        linePaint.setColor(Color.parseColor("#9E9E9E"));
        linePaint.setStrokeWidth(0.5f);

        footerPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        footerPaint.setColor(Color.GRAY);
        footerPaint.setTextSize(8f);
    }

    private static class PageContext {
        final PdfDocument document;
        PdfDocument.Page page;
        Canvas canvas;
        float y;

        PageContext(PdfDocument doc) {
            this.document = doc;
        }

        void newPage(SolidPDFReportGenerator gen) {
            if (page != null) {
                gen.finishPage(document, canvas);
                document.finishPage(page);
            }
            PdfDocument.PageInfo pageInfo = new PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, ++gen.pageNumber).create();
            page = document.startPage(pageInfo);
            canvas = page.getCanvas();
            y = MARGIN_TOP;
        }

        void ensureSpace(SolidPDFReportGenerator gen, float neededHeight) {
            if (page == null || y + neededHeight > PAGE_HEIGHT - MARGIN_BOTTOM - 15f) {
                newPage(gen);
            }
        }

        void finish(SolidPDFReportGenerator gen) {
            if (page != null) {
                gen.finishPage(document, canvas);
                document.finishPage(page);
                page = null;
            }
        }
    }

    /**
     * @deprecated Use {@link #generateReport(Context, File, String, File)} instead.
     * Raw console logs are excluded from the PDF report; only engineering calculation data is exported.
     */
    @Deprecated
    public boolean generateReport(Context context, File outputFile, String projectName, String logText) {
        return generateReport(context, outputFile, projectName, (File) null);
    }

    public boolean generateReport(Context context, File outputFile, String projectName, File workDir) {
        PdfDocument document = new PdfDocument();
        try {
            SolidResults values = SolidResults.read(workDir);
            if (values.displacements.isEmpty() && values.stresses.isEmpty()) return false;
            pageNumber = 0;
            PageContext ctx = new PageContext(document);
            drawCoverPage(document, projectName);
            ctx.newPage(this);
            drawSummaryPage(ctx, values, workDir);
            ctx.finish(this);
            try (FileOutputStream fos = new FileOutputStream(outputFile)) {
                document.writeTo(fos);
            }
            Log.i(TAG, "Solid PDF report generated successfully: " + outputFile.getAbsolutePath());
            return true;

        } catch (Exception e) {
            Log.e(TAG, "Error generating Solid PDF: " + e.getMessage(), e);
            return false;
        } finally {
            document.close();
        }
    }

    /**
     * Backward-compatible overload. The logText parameter is ignored to keep the PDF report
     * focused strictly on engineering calculation data without raw console logs.
     */
    public boolean generateReport(Context context, File outputFile, String projectName, File workDir, String logText) {
        return generateReport(context, outputFile, projectName, workDir);
    }

    private void finishPage(PdfDocument document, Canvas canvas) {
        String footer = String.format(Locale.US, "Structural Analysis FEA 3D | 3D Solid Analysis | Page %d", pageNumber);
        canvas.drawText(footer, MARGIN_LEFT, PAGE_HEIGHT - 20f, footerPaint);

        String dateStr = new SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).format(new Date());
        float dateWidth = footerPaint.measureText(dateStr);
        canvas.drawText(dateStr, PAGE_WIDTH - MARGIN_RIGHT - dateWidth, PAGE_HEIGHT - 20f, footerPaint);

        canvas.drawLine(MARGIN_LEFT, PAGE_HEIGHT - 32f, PAGE_WIDTH - MARGIN_RIGHT, PAGE_HEIGHT - 32f, linePaint);
    }

    private void drawCoverPage(PdfDocument document, String projectName) {
        PdfDocument.PageInfo pageInfo = new PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, ++pageNumber).create();
        PdfDocument.Page page = document.startPage(pageInfo);
        Canvas canvas = page.getCanvas();

        float y = 120f;

        Paint bigTitle = new Paint(titlePaint);
        bigTitle.setTextSize(20f);
        String title = "3D SOLID ANALYSIS REPORT";
        float titleWidth = bigTitle.measureText(title);
        canvas.drawText(title, (PAGE_WIDTH - titleWidth) / 2f, y, bigTitle);
        y += 8f;

        Paint accentLine = new Paint();
        accentLine.setColor(Color.parseColor("#1A237E"));
        accentLine.setStrokeWidth(2f);
        canvas.drawLine((PAGE_WIDTH - titleWidth) / 2f, y, (PAGE_WIDTH + titleWidth) / 2f, y, accentLine);
        y += 40f;

        String[][] info = {
                {"Project:", projectName != null ? projectName : "3D Solid Analysis"},
                {"Software:", "Structural Analysis FEA 3D"},
                {"Date:", new SimpleDateFormat("MMMM dd, yyyy", Locale.US).format(new Date())},
                {"Engine:", "CalculiX"},
                {"Platform:", "Android"}
        };

        Paint labelPaint = new Paint(headerPaint);
        labelPaint.setTextSize(11f);
        Paint valuePaint = new Paint(bodyPaint);
        valuePaint.setTextSize(11f);
        valuePaint.setTypeface(Typeface.DEFAULT);

        for (String[] row : info) {
            canvas.drawText(row[0], MARGIN_LEFT + 40f, y, labelPaint);
            canvas.drawText(row[1], MARGIN_LEFT + 170f, y, valuePaint);
            y += 22f;
        }

        y += 30f;
        canvas.drawLine(MARGIN_LEFT + 20f, y, PAGE_WIDTH - MARGIN_RIGHT - 20f, y, linePaint);
        y += 30f;

        Paint noticePaint = new Paint(bodyPaint);
        noticePaint.setTextSize(9f);
        noticePaint.setColor(Color.GRAY);
        String[] notice = {
                "This report is generated for solid mechanics calculation and reference using CalculiX.",
                "The structural engineer is responsible for validating all boundary conditions and results."
        };

        for (String line : notice) {
            float lineWidth = noticePaint.measureText(line);
            canvas.drawText(line, (PAGE_WIDTH - lineWidth) / 2f, y, noticePaint);
            y += 14f;
        }

        finishPage(document, canvas);
        document.finishPage(page);
    }

    private void drawSummaryPage(PageContext ctx, SolidResults results, File workDir) {
        ctx.ensureSpace(this, 30f);
        ctx.canvas.drawText("EXECUTIVE SUMMARY (FEA SOLID RESULTS)", MARGIN_LEFT, ctx.y, headerPaint);
        ctx.y += 6f;
        ctx.canvas.drawLine(MARGIN_LEFT, ctx.y, PAGE_WIDTH - MARGIN_RIGHT, ctx.y, linePaint);
        ctx.y += 18f;

        List<DispEntry> dispList = results.displacements;
        List<StressEntry> stressList = results.stresses;
        DispEntry peak = dispList.isEmpty() ? null : dispList.get(0);
        StressEntry stress = stressList.isEmpty() ? null : stressList.get(0);
        SimulationSetup setup = parseSimulationSetup(workDir);

        ctx.ensureSpace(this, 120f);
        ctx.canvas.drawText("1. Simulation & Boundary Condition Parameters", MARGIN_LEFT, ctx.y, subHeaderPaint);
        ctx.y += 14f;

        String[] paramHeaders = {"Configuration Item", "Parameter Specification"};
        float[] paramColWidths = {180f, 330f}; // Sum = 510f
        ctx.y = drawTableHeader(ctx, paramHeaders, paramColWidths);

        ctx.y = drawTableRow(ctx, new String[]{"Finite Element Formulation", setup.elementType}, paramColWidths);
        ctx.y = drawTableRow(ctx, new String[]{"Constitutive Material", setup.material}, paramColWidths);
        ctx.y = drawTableRow(ctx, new String[]{"Applied Mechanical Load", setup.loadDesc}, paramColWidths);
        ctx.y = drawTableRow(ctx, new String[]{"Fixed region -> loaded region", setup.fixedDesc}, paramColWidths);
        ctx.y += 16f;

        ctx.ensureSpace(this, 120f);
        ctx.canvas.drawText("2. Peak Response Extremes", MARGIN_LEFT, ctx.y, subHeaderPaint);
        ctx.y += 14f;

        String[] peakHeaders = {"Response Quantity", "Peak Value", "Location in Mesh"};
        float[] peakColWidths = {160f, 150f, 200f}; // Sum = 510f
        ctx.y = drawTableHeader(ctx, peakHeaders, peakColWidths);

        ctx.y = drawTableRow(ctx, new String[]{
                "Max Nodal Displacement (|U|)",
                peak == null ? "N/A" : String.format(Locale.US, "%.6g mm", peak.mag),
                peak == null ? "N/A" : "Node ID: " + peak.nodeId
        }, peakColWidths);

        ctx.y = drawTableRow(ctx, new String[]{
                "Max Von Mises Stress (sigma_v)",
                stress == null ? "N/A" : String.format(Locale.US, "%.6g MPa", stress.vm),
                stress == null ? "N/A" : String.format(Locale.US, "Element %d (Int. Pt %d)", stress.elemId, stress.intPt)
        }, peakColWidths);
        ctx.y += 16f;

        // Top Displacements Table
        if (!dispList.isEmpty()) {
            int count = Math.min(dispList.size(), 8);

            ctx.ensureSpace(this, 35f);
            ctx.canvas.drawText("3. Critical Displacement Concentrations (Top Nodes)", MARGIN_LEFT, ctx.y, subHeaderPaint);
            ctx.y += 14f;

            String[] dispHeaders = {"Node ID", "Ux (mm)", "Uy (mm)", "Uz (mm)", "Total |U| (mm)"};
            float[] dispColWidths = {70f, 110f, 110f, 110f, 110f}; // Sum = 510f
            ctx.y = drawTableHeader(ctx, dispHeaders, dispColWidths);

            for (int i = 0; i < count; i++) {
                ctx.ensureSpace(this, 16f);
                DispEntry de = dispList.get(i);
                String[] row = {
                        String.valueOf(de.nodeId),
                        String.format(Locale.US, "%.4e", de.ux),
                        String.format(Locale.US, "%.4e", de.uy),
                        String.format(Locale.US, "%.4e", de.uz),
                        String.format(Locale.US, "%.4e", de.mag)
                };
                ctx.y = drawTableRow(ctx, row, dispColWidths);
            }
            ctx.y += 16f;
        }

        // Top Stresses Table
        if (!stressList.isEmpty()) {
            int count = Math.min(stressList.size(), 8);

            ctx.ensureSpace(this, 35f);
            ctx.canvas.drawText("4. Critical Von Mises Stress Concentrations (Top Elements)", MARGIN_LEFT, ctx.y, subHeaderPaint);
            ctx.y += 14f;

            String[] stressHeaders = {"Elem ID", "Int. Pt", "S_xx (MPa)", "S_yy (MPa)", "S_zz (MPa)", "Von Mises (MPa)"};
            float[] stressColWidths = {65f, 45f, 100f, 100f, 100f, 100f}; // Sum = 510f
            ctx.y = drawTableHeader(ctx, stressHeaders, stressColWidths);

            for (int i = 0; i < count; i++) {
                ctx.ensureSpace(this, 16f);
                StressEntry se = stressList.get(i);
                String[] row = {
                        String.valueOf(se.elemId),
                        String.valueOf(se.intPt),
                        String.format(Locale.US, "%.5g", se.sxx),
                        String.format(Locale.US, "%.5g", se.syy),
                        String.format(Locale.US, "%.5g", se.szz),
                        String.format(Locale.US, "%.5g", se.vm)
                };
                ctx.y = drawTableRow(ctx, row, stressColWidths);
            }
            ctx.y += 16f;
        }

        ctx.ensureSpace(this, 120f);
        ctx.canvas.drawText("5. Reading the results", MARGIN_LEFT, ctx.y, subHeaderPaint);
        ctx.y += 14f;
        String source = results.fromFrd ? "FRD, last displacement block" : "DAT, last reported increment";
        ctx.y = drawWrappedText(ctx, "Source: " + source + ". N/A means the quantity was not reported. " +
                "The model is assumed to use N and mm. Check these units for imported inputs.",
                MARGIN_LEFT, USABLE_WIDTH, 12f, bodyPaint);
        if (stress != null) {
            ctx.y = drawWrappedText(ctx, "Von Mises stress includes all six stress components at each integration point. " +
                    "The table shows the three normal components. Check mesh convergence near supports and concentrated loads.",
                    MARGIN_LEFT, USABLE_WIDTH, 12f, bodyPaint);
        }
    }

    public static class SimulationSetup {
        public String elementType = "Not specified";
        public String material = "Not specified";
        public String loadDesc = "Not specified";
        public String fixedDesc = "Not specified";
    }

    public static SimulationSetup parseSimulationSetup(File workDir) {
        SimulationSetup setup = new SimulationSetup();
        if (workDir == null || !workDir.exists()) return setup;

        File inpFile = new File(workDir, "job_solid.inp");
        if (!inpFile.exists()) return setup;

        try (java.io.BufferedReader reader = new java.io.BufferedReader(new java.io.FileReader(inpFile))) {
            String line;
            String foundElem = null;
            String foundMat = null;
            String foundE = null, foundNu = null;
            String foundLoad = null;
            String foundBoundary = null;
            int foundDof = 2;
            double firstNodalLoad = Double.NaN;
            boolean inElastic = false;
            boolean inCload = false;

            while ((line = reader.readLine()) != null) {
                String trimmed = line.trim();
                if (trimmed.startsWith("** ELEMENT_TYPE:")) {
                    foundElem = trimmed.substring(16).trim();
                } else if (trimmed.startsWith("** MATERIAL:")) {
                    foundMat = trimmed.substring(12).trim();
                } else if (trimmed.startsWith("** TOTAL_LOAD:")) {
                    foundLoad = trimmed.substring(14).trim();
                } else if (trimmed.startsWith("** BOUNDARY:")) {
                    foundBoundary = trimmed.substring(12).trim();
                }

                String upper = trimmed.toUpperCase(Locale.US);
                if (upper.contains("*ELEMENT") && upper.contains("TYPE=")) {
                    int idx = upper.indexOf("TYPE=");
                    int endIdx = upper.indexOf(",", idx);
                    if (endIdx == -1) endIdx = upper.length();
                    String rawType = upper.substring(idx + 5, endIdx).trim();
                    if (foundElem == null) foundElem = rawType;
                } else if (upper.startsWith("*MATERIAL")) {
                    int idx = upper.indexOf("NAME=");
                    if (idx != -1) {
                        String mName = trimmed.substring(idx + 5).trim();
                        if (foundMat == null) foundMat = mName;
                    }
                } else if (upper.startsWith("*ELASTIC")) {
                    inElastic = true;
                    continue;
                } else if (inElastic && !upper.startsWith("*")) {
                    String[] parts = trimmed.split(",");
                    if (parts.length >= 2) {
                        foundE = parts[0].trim();
                        foundNu = parts[1].trim();
                    }
                    inElastic = false;
                } else if (upper.startsWith("*CLOAD")) {
                    inCload = true;
                    continue;
                } else if (inCload && !upper.startsWith("*")) {
                    String[] parts = trimmed.split(",");
                    if (parts.length >= 3) {
                        try {
                            foundDof = Integer.parseInt(parts[1].trim());
                            firstNodalLoad = Double.parseDouble(parts[2].trim().replace('D', 'E'));
                        } catch (Exception ignore) {}
                    }
                    inCload = false;
                }
            }

            if (foundElem != null) {
                setup.elementType = formatElementTypeReadable(foundElem);
            }
            if (foundMat != null) {
                if (!foundMat.contains("(E=") && !foundMat.contains("(E =") && foundE != null && foundNu != null) {
                    try {
                        double eVal = Double.parseDouble(foundE);
                        double nuVal = Double.parseDouble(foundNu);
                        setup.material = String.format(Locale.US, "%s (E = %,.0f MPa, nu = %.2f)", foundMat, eVal, nuVal);
                    } catch (Exception e) {
                        setup.material = foundMat + " (E=" + foundE + ", nu=" + foundNu + ")";
                    }
                } else {
                    setup.material = foundMat;
                }
            }
            if (foundLoad != null) {
                setup.loadDesc = formatLoadDescription(foundLoad);
            } else if (Double.isFinite(firstNodalLoad)) {
                setup.loadDesc = String.format(Locale.US, "First CLOAD: %.6g N per node (DOF %d)", firstNodalLoad, foundDof);
            }
            if (foundBoundary != null) setup.fixedDesc = foundBoundary;
        } catch (Exception e) {
            Log.w(TAG, "Error parsing simulation setup from inp: " + e.getMessage());
        }

        return setup;
    }

    private static String formatElementTypeReadable(String raw) {
        if (raw.contains(",")) return raw;
        String u = raw.toUpperCase(Locale.US).trim();
        if (u.contains("C3D10")) return "C3D10 (2nd-Order 10-Node Quadratic Tetrahedron)";
        if (u.contains("C3D20R")) return "C3D20R (2nd-Order 20-Node Reduced-Integration Hexahedron)";
        if (u.contains("C3D20")) return "C3D20 (2nd-Order 20-Node Quadratic Hexahedron)";
        if (u.contains("C3D4")) return "C3D4 (1st-Order 4-Node Linear Tetrahedron)";
        if (u.contains("C3D8R")) return "C3D8R (1st-Order 8-Node Reduced-Integration Hexahedron)";
        if (u.contains("C3D8")) return "C3D8 (1st-Order 8-Node Linear Hexahedron / Brick)";
        if (u.contains("C3D15")) return "C3D15 (2nd-Order 15-Node Quadratic Wedge / Prism)";
        if (u.contains("C3D6")) return "C3D6 (1st-Order 6-Node Linear Wedge / Prism)";
        return raw;
    }

    private static String formatLoadDescription(String rawComment) {
        try {
            int dof = 2;
            if (rawComment.contains("DOF=1")) dof = 1;
            else if (rawComment.contains("DOF=3")) dof = 3;
            String dir = (dof == 1) ? "Horizontal X / Axial DOF 1"
                       : (dof == 3) ? "Lateral Depth Z / Lateral DOF 3"
                       : "Vertical Y / Transverse DOF 2";
            String res = rawComment.replace("DOF=" + dof, "Direction: " + dir);
            res = res.replaceAll("NODES=(\\d+)", "$1 nodes");
            return res;
        } catch (Exception e) {
            return rawComment;
        }
    }


    private float drawTableHeader(PageContext ctx, String[] headers, float[] colWidths) {
        float rowHeight = 15f;
        float x = MARGIN_LEFT;
        Paint headerBg = new Paint();
        headerBg.setColor(Color.parseColor("#1A237E"));
        ctx.canvas.drawRect(x, ctx.y - 10f, x + sumArray(colWidths), ctx.y + rowHeight - 6f, headerBg);
        for (int i = 0; i < headers.length; i++) {
            ctx.canvas.drawText(headers[i], x + 4f, ctx.y + 2f, tableHeaderPaint);
            x += colWidths[i];
        }
        return ctx.y + rowHeight;
    }

    private float drawTableRow(PageContext ctx, String[] values, float[] colWidths) {
        float rowHeight = 13.5f;
        float x = MARGIN_LEFT;
        Paint rowBg = new Paint();
        int rowIndex = (int) ((ctx.y - MARGIN_TOP) / rowHeight);
        rowBg.setColor(rowIndex % 2 == 0 ? Color.parseColor("#F5F5F5") : Color.WHITE);
        ctx.canvas.drawRect(x, ctx.y - 9f, x + sumArray(colWidths), ctx.y + rowHeight - 7f, rowBg);
        ctx.canvas.drawLine(x, ctx.y + rowHeight - 7f, x + sumArray(colWidths), ctx.y + rowHeight - 7f, linePaint);
        for (int i = 0; i < values.length && i < colWidths.length; i++) {
            String text = values[i];
            if (text == null) text = "N/A";
            float maxWidth = colWidths[i] - 6f;
            if (tablePaint.measureText(text) > maxWidth) {
                while (text.length() > 1 && tablePaint.measureText(text + "…") > maxWidth) {
                    text = text.substring(0, text.length() - 1);
                }
                text += "…";
            }
            ctx.canvas.drawText(text, x + 3f, ctx.y + 1.5f, tablePaint);
            x += colWidths[i];
        }
        return ctx.y + rowHeight;
    }

    private float drawWrappedText(PageContext ctx, String text, float x, float maxWidth, float lineHeight, Paint paint) {
        if (text == null || text.isEmpty()) return ctx.y;
        String[] words = text.split(" ");
        StringBuilder currentLine = new StringBuilder();

        for (String word : words) {
            String testLine = currentLine.length() == 0 ? word : currentLine + " " + word;
            if (paint.measureText(testLine) <= maxWidth) {
                currentLine.append(currentLine.length() == 0 ? "" : " ").append(word);
            } else {
                if (currentLine.length() > 0) {
                    ctx.ensureSpace(this, lineHeight + 4f);
                    ctx.canvas.drawText(currentLine.toString(), x, ctx.y, paint);
                    ctx.y += lineHeight;
                    currentLine = new StringBuilder(word);
                } else {
                    ctx.ensureSpace(this, lineHeight + 4f);
                    ctx.canvas.drawText(word, x, ctx.y, paint);
                    ctx.y += lineHeight;
                }
            }
        }
        if (currentLine.length() > 0) {
            ctx.ensureSpace(this, lineHeight + 4f);
            ctx.canvas.drawText(currentLine.toString(), x, ctx.y, paint);
            ctx.y += lineHeight;
        }
        return ctx.y;
    }

    private float sumArray(float[] arr) {
        float sum = 0;
        for (float v : arr) sum += v;
        return sum;
    }
}

