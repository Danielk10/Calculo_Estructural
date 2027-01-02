package com.diamon.civil.structural.export;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.pdf.PdfDocument;
import android.util.Log;

import com.diamon.civil.structural.engine.FrameAnalysisEngine;
import com.diamon.civil.structural.engine.MemberActions;
import com.diamon.civil.structural.engine.StructuralBeamDatParser;
import com.diamon.civil.structural.engine.StructuralModel;

import java.io.File;
import java.io.FileOutputStream;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Date;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/** Static model and numerical results, with the source identified for each quantity. */
public class PDFReportGenerator {
    private static final String TAG = "PDFReportGenerator";

    // Standard A4 dimensions in PostScript points (72 points/inch)
    private static final int PAGE_WIDTH = 595;
    private static final int PAGE_HEIGHT = 842;
    private static final float MARGIN_LEFT = 38f;
    private static final float MARGIN_RIGHT = 38f;
    private static final float MARGIN_TOP = 46f;
    private static final float MARGIN_BOTTOM = 46f;
    private static final float USABLE_WIDTH = PAGE_WIDTH - MARGIN_LEFT - MARGIN_RIGHT; // 519f

    private final Paint titlePaint;
    private final Paint headerPaint;
    private final Paint subHeaderPaint;
    private final Paint bodyPaint;
    private final Paint boldBodyPaint;
    private final Paint tablePaint;
    private final Paint tableHeaderPaint;
    private final Paint linePaint;
    private final Paint footerPaint;
    private final Paint passStatusPaint;
    private final Paint failStatusPaint;

    private int pageNumber = 0;

    public PDFReportGenerator() {
        titlePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        titlePaint.setColor(Color.parseColor("#0D1B2A"));
        titlePaint.setTextSize(17f);
        titlePaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));

        headerPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        headerPaint.setColor(Color.parseColor("#1A237E")); // Deep Navy Blue
        headerPaint.setTextSize(12f);
        headerPaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));

        subHeaderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        subHeaderPaint.setColor(Color.parseColor("#283593")); // Indigo Blue
        subHeaderPaint.setTextSize(9.8f);
        subHeaderPaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));

        bodyPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        bodyPaint.setColor(Color.parseColor("#212529"));
        bodyPaint.setTextSize(8.2f);
        bodyPaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.NORMAL));

        boldBodyPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        boldBodyPaint.setColor(Color.parseColor("#1A237E"));
        boldBodyPaint.setTextSize(8.2f);
        boldBodyPaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));

        tablePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        tablePaint.setColor(Color.parseColor("#212529"));
        tablePaint.setTextSize(7.6f);
        tablePaint.setTypeface(Typeface.create(Typeface.MONOSPACE, Typeface.NORMAL));

        tableHeaderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        tableHeaderPaint.setColor(Color.WHITE);
        tableHeaderPaint.setTextSize(7.6f);
        tableHeaderPaint.setTypeface(Typeface.create(Typeface.MONOSPACE, Typeface.BOLD));

        linePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        linePaint.setColor(Color.parseColor("#BDBDBD"));
        linePaint.setStrokeWidth(0.6f);

        footerPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        footerPaint.setColor(Color.parseColor("#757575"));
        footerPaint.setTextSize(7.5f);

        passStatusPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        passStatusPaint.setColor(Color.parseColor("#2E7D32")); // Forest Green
        passStatusPaint.setTextSize(7.6f);
        passStatusPaint.setTypeface(Typeface.create(Typeface.MONOSPACE, Typeface.BOLD));

        failStatusPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        failStatusPaint.setColor(Color.parseColor("#C62828")); // Deep Red
        failStatusPaint.setTextSize(7.6f);
        failStatusPaint.setTypeface(Typeface.create(Typeface.MONOSPACE, Typeface.BOLD));
    }

    public static class PageContext {
        final PdfDocument document;
        PdfDocument.Page page;
        Canvas canvas;
        float y;
        final PDFReportGenerator generator;
        String[] columnHeaders;
        float[] columnWidths;
        PdfDocument.Page headerPage;

        PageContext(PdfDocument doc, PDFReportGenerator gen) {
            this.document = doc;
            this.generator = gen;
        }

        public void newPage() {
            if (page != null) {
                generator.finishPage(document, canvas);
                document.finishPage(page);
            }
            PdfDocument.PageInfo pageInfo = new PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, ++generator.pageNumber).create();
            page = document.startPage(pageInfo);
            canvas = page.getCanvas();
            y = MARGIN_TOP;
        }

        public void ensureSpace(float neededHeight) {
            if (page == null || y + neededHeight > PAGE_HEIGHT - MARGIN_BOTTOM - 12f) {
                newPage();
            }
        }

        void finish() {
            if (page != null) {
                generator.finishPage(document, canvas);
                document.finishPage(page);
                page = null;
            }
        }
    }

    public static class MaterialInfo {
        public String name;
        public String type;
        public double E_GPa;
        public double G_GPa;
        public double nu;
        public double rho_kg_m3;
        public double strength_MPa; // Fy for steel, f'c for concrete
        public double fu_MPa;       // Tensile strength
        public double alpha_therm;  // 1/C

        public MaterialInfo(String name, String type, double E_GPa, double G_GPa, double nu,
                            double rho_kg_m3, double strength_MPa, double fu_MPa, double alpha_therm) {
            this.name = name;
            this.type = type;
            this.E_GPa = E_GPa;
            this.G_GPa = G_GPa;
            this.nu = nu;
            this.rho_kg_m3 = rho_kg_m3;
            this.strength_MPa = strength_MPa;
            this.fu_MPa = fu_MPa;
            this.alpha_therm = alpha_therm;
        }

        public MaterialInfo(String name, double E_GPa, double nu, double rho_kg_m3, double strength_MPa) {
            this(name, "Structural Material", E_GPa, E_GPa / (2.0 * (1.0 + nu)), nu, rho_kg_m3, strength_MPa, strength_MPa * 1.5, 1.2e-5);
        }
    }

    public static class SectionInfo {
        public String name;
        public String type;
        public double A_cm2;
        public double Iz_cm4; // Major inertia I33
        public double Iy_cm4; // Minor inertia I22
        public double Sz_cm3; // Major elastic modulus S33
        public double Sy_cm3; // Minor elastic modulus S22
        public double Zz_cm3; // Major plastic modulus Z33
        public double Zy_cm3; // Minor plastic modulus Z22
        public double J_cm4;  // Torsional constant
        public double Cw_cm6; // Warping constant
        public double r33_cm; // Major radius of gyration
        public double r22_cm; // Minor radius of gyration
        public double Av2_cm2;// Major shear area (web)
        public double Av3_cm2;// Minor shear area (flanges)
        public double d_mm;   // Depth
        public double b_mm;   // Width
        public double tf_mm;  // Flange thickness
        public double tw_mm;  // Web thickness

        public SectionInfo(String name, String type, double A_cm2, double Iz_cm4, double Iy_cm4,
                           double Sz_cm3, double Sy_cm3, double Zz_cm3, double Zy_cm3,
                           double J_cm4, double Cw_cm6, double r33_cm, double r22_cm,
                           double Av2_cm2, double Av3_cm2, double d_mm, double b_mm, double tf_mm, double tw_mm) {
            this.name = name;
            this.type = type;
            this.A_cm2 = A_cm2;
            this.Iz_cm4 = Iz_cm4;
            this.Iy_cm4 = Iy_cm4;
            this.Sz_cm3 = Sz_cm3;
            this.Sy_cm3 = Sy_cm3;
            this.Zz_cm3 = Zz_cm3;
            this.Zy_cm3 = Zy_cm3;
            this.J_cm4 = J_cm4;
            this.Cw_cm6 = Cw_cm6;
            this.r33_cm = r33_cm;
            this.r22_cm = r22_cm;
            this.Av2_cm2 = Av2_cm2;
            this.Av3_cm2 = Av3_cm2;
            this.d_mm = d_mm;
            this.b_mm = b_mm;
            this.tf_mm = tf_mm;
            this.tw_mm = tw_mm;
        }

        public SectionInfo(String name, String type, double A_cm2, double Iz_cm4, double Iy_cm4, double Sz_cm3, double J_cm4) {
            this(name, type, A_cm2, Iz_cm4, Iy_cm4, Sz_cm3, Sz_cm3 * 0.35, Sz_cm3 * 1.14, Sz_cm3 * 0.50,
                    J_cm4, Iz_cm4 * 30.0, Math.sqrt(Iz_cm4 / Math.max(A_cm2, 0.1)), Math.sqrt(Iy_cm4 / Math.max(A_cm2, 0.1)),
                    A_cm2 * 0.35, A_cm2 * 0.65, 200.0, 200.0, 12.0, 8.0);
        }
    }

    public static MaterialInfo getMaterialProps(StructuralModel model, String name) {
        if (model != null && model.customMaterials != null && name != null) {
            for (StructuralModel.CustomMaterial cm : model.customMaterials) {
                if (name.equalsIgnoreCase(cm.name)) {
                    double E_GPa = cm.E / 1000.0;
                    double nu = cm.nu;
                    double G_GPa = E_GPa / (2.0 * (1.0 + nu));
                    double strength = cm.yieldStrength > 0 ? cm.yieldStrength : (cm.fc > 0 ? cm.fc : Double.NaN);
                    return new MaterialInfo(cm.name, "Custom Material", E_GPa, G_GPa, nu, cm.rho, strength, Double.NaN, 1.2e-5);
                }
            }
        }
        return getMaterialProps(name);
    }

    public static MaterialInfo getMaterialProps(String name) {
        if (name == null) name = "Structural Steel A36";
        String lower = name.toLowerCase(Locale.US);
        if (lower.contains("a572") || lower.contains("gr50")) {
            return new MaterialInfo(name, "Structural Steel (High Strength)", 200.0, 76.9, 0.30, 7850.0, 345.0, 450.0, 1.2e-5);
        } else if (lower.contains("s355")) {
            return new MaterialInfo(name, "Structural Steel S355", 210.0, 80.77, 0.30, 7850.0, 355.0, Double.NaN, 1.2e-5);
        } else if (lower.contains("s275") || lower.contains("a500")) {
            return new MaterialInfo(name, "Structural Steel (Grade S275)", 200.0, 76.9, 0.30, 7850.0, 275.0, 430.0, 1.2e-5);
        } else if (lower.contains("concrete") && (lower.contains("30") || lower.contains("c30"))) {
            return new MaterialInfo(name, "Reinforced Concrete f'c=30MPa", 25.7, 10.7, 0.20, 2400.0, 30.0, 3.2, 1.0e-5);
        } else if (lower.contains("concrete") || lower.contains("c25") || lower.contains("c20")) {
            return new MaterialInfo(name, "Reinforced Concrete f'c=25MPa", 23.5, 9.8, 0.20, 2400.0, 25.0, 2.8, 1.0e-5);
        } else if (lower.contains("aluminum") || lower.contains("6061")) {
            return new MaterialInfo(name, "Structural Aluminum 6061-T6", 68.9, 25.9, 0.33, 2700.0, 276.0, 310.0, 2.3e-5);
        } else if (lower.contains("wood") || lower.contains("timber")) {
            return new MaterialInfo(name, "Structural Timber / Wood", 12.4, 0.7, 0.29, 530.0, 50.0, 65.0, 0.5e-5);
        } else {
            return new MaterialInfo(name, "Structural Carbon Steel A36", 200.0, 76.9, 0.30, 7850.0, 250.0, 400.0, 1.2e-5);
        }
    }

    public static SectionInfo getSectionProps(String name) {
        if (name == null) name = "HEB200";
        String upper = name.toUpperCase(Locale.US);
        if (upper.contains("HEB200")) {
            return new SectionInfo(name, "Wide Flange / I-Beam", 78.10, 5696.0, 2003.0, 570.0, 200.3, 642.5, 305.8,
                    59.3, 171100.0, 8.54, 5.07, 25.20, 52.90, 200.0, 200.0, 15.0, 9.0);
        } else if (upper.contains("HEB300")) {
            return new SectionInfo(name, "Wide Flange / I-Beam", 149.10, 25170.0, 8563.0, 1680.0, 570.9, 1869.0, 870.0,
                    185.0, 1688000.0, 13.00, 7.58, 44.00, 105.00, 300.0, 300.0, 19.0, 11.0);
        } else if (upper.contains("IPE200")) {
            return new SectionInfo(name, "Standard I-Beam", 28.50, 1943.0, 142.0, 194.0, 28.5, 220.6, 44.6,
                    6.98, 12990.0, 8.26, 2.24, 14.00, 14.50, 200.0, 100.0, 8.5, 5.6);
        } else if (upper.contains("IPE300")) {
            return new SectionInfo(name, "Standard I-Beam", 53.80, 8356.0, 604.0, 557.0, 80.5, 628.4, 125.2,
                    20.1, 125900.0, 12.46, 3.35, 25.68, 28.12, 300.0, 150.0, 10.7, 7.1);
        } else if (upper.contains("IPE400")) {
            return new SectionInfo(name, "Standard I-Beam", 84.50, 23130.0, 1634.0, 1160.0, 181.6, 1307.0, 284.3,
                    51.4, 580000.0, 16.55, 4.40, 42.70, 41.80, 400.0, 180.0, 13.5, 8.6);
        } else if (upper.contains("W8X31")) {
            return new SectionInfo(name, "Wide Flange Column", 58.90, 4580.0, 1540.0, 450.0, 151.6, 508.0, 231.0,
                    22.1, 142000.0, 8.81, 5.12, 20.50, 38.40, 203.2, 203.2, 11.0, 7.2);
        } else if (upper.contains("W12X50")) {
            return new SectionInfo(name, "Wide Flange Girder", 94.80, 16400.0, 2340.0, 1060.0, 228.3, 1180.0, 352.0,
                    57.9, 510000.0, 13.16, 4.97, 36.00, 58.80, 310.0, 205.0, 16.3, 9.4);
        } else if (upper.contains("L100") || upper.contains("ANGLE")) {
            return new SectionInfo(name, "Equal Angle L-Shape", 19.20, 177.0, 177.0, 25.0, 25.0, 44.0, 44.0,
                    6.36, 720.0, 3.04, 3.04, 9.60, 9.60, 100.0, 100.0, 10.0, 10.0);
        } else if (upper.contains("HSS") || upper.contains("TUBE")) {
            return new SectionInfo(name, "Hollow Structural Tube", 22.10, 329.0, 329.0, 65.8, 65.8, 78.5, 78.5,
                    531.0, 0.0, 3.86, 3.86, 10.80, 10.80, 100.0, 100.0, 6.0, 6.0);
        } else if (upper.contains("CIRCULAR") || upper.contains("PIPE")) {
            return new SectionInfo(name, "Circular Pipe / Tube", 59.70, 2640.0, 2640.0, 264.0, 264.0, 355.0, 355.0,
                    5280.0, 0.0, 6.65, 6.65, 29.80, 29.80, 200.0, 200.0, 10.0, 10.0);
        } else if (upper.contains("200X300") || upper.contains("20X30")) {
            return new SectionInfo(name, "Rectangular Section 200x300", 600.0, 45000.0, 20000.0, 3000.0, 2000.0, 4500.0, 3000.0,
                    36000.0, 0.0, 8.66, 5.77, 500.0, 500.0, 300.0, 200.0, 300.0, 200.0);
        } else if (upper.contains("150X300") || upper.contains("15X30")) {
            return new SectionInfo(name, "Rectangular Section 150x300", 450.0, 33750.0, 11250.0, 2250.0, 1500.0, 3375.0, 2250.0,
                    22000.0, 0.0, 8.66, 5.00, 375.0, 375.0, 300.0, 150.0, 300.0, 150.0);
        } else if (upper.contains("300X400") || upper.contains("30X40")) {
            return new SectionInfo(name, "Rectangular Concrete 300x400", 1200.0, 160000.0, 90000.0, 8000.0, 6000.0, 12000.0, 9000.0,
                    143000.0, 0.0, 11.55, 8.66, 1000.0, 1000.0, 400.0, 300.0, 400.0, 300.0);
        } else {
            java.util.regex.Matcher m = java.util.regex.Pattern.compile("(\\d+)[Xx](\\d+)").matcher(name);
            if (m.find()) {
                try {
                    double b_mm = Double.parseDouble(m.group(1));
                    double d_mm = Double.parseDouble(m.group(2));
                    double A_cm2 = (b_mm * d_mm) / 100.0;
                    double Iz_cm4 = (b_mm * Math.pow(d_mm, 3)) / (12.0 * 10000.0);
                    double Iy_cm4 = (d_mm * Math.pow(b_mm, 3)) / (12.0 * 10000.0);
                    double Wz_cm3 = (b_mm * Math.pow(d_mm, 2)) / (6.0 * 1000.0);
                    double Wy_cm3 = (d_mm * Math.pow(b_mm, 2)) / (6.0 * 1000.0);
                    double Wplz = (b_mm * Math.pow(d_mm, 2)) / (4.0 * 1000.0);
                    double Wply = (d_mm * Math.pow(b_mm, 2)) / (4.0 * 1000.0);
                    double It = (Math.max(b_mm, d_mm) * Math.pow(Math.min(b_mm, d_mm), 3) * (1.0 / 3.0 - 0.21 * (Math.min(b_mm, d_mm) / Math.max(b_mm, d_mm)))) / 10000.0;
                    double rz = Math.sqrt(Iz_cm4 / Math.max(A_cm2, 1e-6));
                    double ry = Math.sqrt(Iy_cm4 / Math.max(A_cm2, 1e-6));
                    double Avz = (5.0 / 6.0) * A_cm2;
                    double Avy = (5.0 / 6.0) * A_cm2;
                    return new SectionInfo(name, "Rectangular Section " + (int) b_mm + "x" + (int) d_mm,
                            A_cm2, Iz_cm4, Iy_cm4, Wz_cm3, Wy_cm3, Wplz, Wply, It, 0.0, rz, ry, Avz, Avy, d_mm, b_mm, d_mm, b_mm);
                } catch (Exception ignored) {
                }
            }
            return new SectionInfo(name, "Standard Beam Section", 50.00, 4000.0, 1000.0, 350.0, 120.0, 400.0, 180.0,
                    30.0, 50000.0, 8.94, 4.47, 18.00, 32.00, 200.0, 150.0, 10.0, 6.0);
        }
    }

    public boolean generateReport(Context context, StructuralModel model, StructuralBeamDatParser.ParseResult result,
                                   String projectName, String engineerName, File outputFile) {
        PdfDocument document = new PdfDocument();
        pageNumber = 0;
        PageContext ctx = new PageContext(document, this);

        try {
            if (model == null || result == null || result.error != null || result.displacements.isEmpty()) {
                return false;
            }
            drawCoverPage(document, projectName, engineerName, result);
            ctx.newPage();
            drawScope(ctx, result);
            drawChapter2_ModelDefinition(ctx, model);
            drawChapter3_LoadingSchemes(ctx, model);
            ctx.newPage();
            drawForceBalance(ctx, model);
            drawDisplacements(ctx, model, result);
            ctx.newPage();
            drawActions(ctx, model, result);
            drawSummary(ctx, result);
            ctx.finish();
            try (FileOutputStream fos = new FileOutputStream(outputFile)) {
                document.writeTo(fos);
            }
            Log.i(TAG, "Professional engineering PDF structural report generated successfully: " + outputFile.getAbsolutePath());
            return true;

        } catch (Exception e) {
            Log.e(TAG, "Error generating PDF report: " + e.getMessage(), e);
            return false;
        } finally {
            document.close();
        }
    }

    private void finishPage(PdfDocument document, Canvas canvas) {
        // Top Document Header Bar
        Paint topHeaderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        topHeaderPaint.setColor(Color.parseColor("#1A237E"));
        topHeaderPaint.setTextSize(7.5f);
        topHeaderPaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));
        canvas.drawText("STRUCTURAL ANALYSIS FEA 3D — CALCULATION REPORT", MARGIN_LEFT, 28f, topHeaderPaint);

        Paint subTopPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        subTopPaint.setColor(Color.parseColor("#757575"));
        subTopPaint.setTextSize(7.2f);
        String codeHeader = "STATIC ANALYSIS";
        float codeWidth = subTopPaint.measureText(codeHeader);
        canvas.drawText(codeHeader, PAGE_WIDTH - MARGIN_RIGHT - codeWidth, 28f, subTopPaint);
        canvas.drawLine(MARGIN_LEFT, 33f, PAGE_WIDTH - MARGIN_RIGHT, 33f, linePaint);

        // Bottom Footer Bar
        canvas.drawLine(MARGIN_LEFT, PAGE_HEIGHT - 32f, PAGE_WIDTH - MARGIN_RIGHT, PAGE_HEIGHT - 32f, linePaint);

        String footerLeft = String.format(Locale.US, "Structural Analysis FEA 3D | Calculation report | Page %d", pageNumber);
        canvas.drawText(footerLeft, MARGIN_LEFT, PAGE_HEIGHT - 20f, footerPaint);

        String dateStr = new SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).format(new Date());
        float dateWidth = footerPaint.measureText(dateStr);
        canvas.drawText(dateStr, PAGE_WIDTH - MARGIN_RIGHT - dateWidth, PAGE_HEIGHT - 20f, footerPaint);
    }

    private void drawCoverPage(PdfDocument document, String projectName, String engineerName, StructuralBeamDatParser.ParseResult result) {
        PdfDocument.PageInfo pageInfo = new PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, ++pageNumber).create();
        PdfDocument.Page page = document.startPage(pageInfo);
        Canvas canvas = page.getCanvas();

        float y = 105f;

        Paint bigTitle = new Paint(titlePaint);
        bigTitle.setTextSize(18.5f);
        bigTitle.setColor(Color.parseColor("#0D1B2A"));
        String title = "STRUCTURAL CALCULATION REPORT";
        float titleWidth = bigTitle.measureText(title);
        canvas.drawText(title, (PAGE_WIDTH - titleWidth) / 2f, y, bigTitle);
        y += 8f;

        Paint accentLine = new Paint();
        accentLine.setColor(Color.parseColor("#1A237E"));
        accentLine.setStrokeWidth(2.2f);
        canvas.drawLine((PAGE_WIDTH - titleWidth) / 2f, y, (PAGE_WIDTH + titleWidth) / 2f, y, accentLine);
        y += 20f;

        Paint subTitle = new Paint(headerPaint);
        subTitle.setTextSize(10.5f);
        subTitle.setColor(Color.parseColor("#283593"));
        String sub = "Linear elastic response under the applied loads";
        float subWidth = subTitle.measureText(sub);
        canvas.drawText(sub, (PAGE_WIDTH - subWidth) / 2f, y, subTitle);
        y += 35f;

        String[][] info = {
                {"Project Title:", projectName != null ? projectName : "Space Frame Structural Calculation"},
                {"Prepared by", engineerName != null ? engineerName : "Not specified"},
                {"Generated", new SimpleDateFormat("MMMM dd, yyyy - HH:mm:ss z", Locale.US).format(new Date())},
                {"Application", "Structural Analysis FEA 3D"},
                {"Displacements", source(result)},
                {"Member forces", forceSource(result)},
                {"Units", "m, mm, kN, kN·m, MPa"}
        };

        Paint labelPaint = new Paint(headerPaint);
        labelPaint.setTextSize(9.8f);
        Paint valuePaint = new Paint(bodyPaint);
        valuePaint.setTextSize(9.8f);
        valuePaint.setTypeface(Typeface.DEFAULT);

        for (String[] row : info) {
            canvas.drawText(row[0], MARGIN_LEFT + 20f, y, labelPaint);
            canvas.drawText(row[1], MARGIN_LEFT + 195f, y, valuePaint);
            y += 20f;
        }

        y += 20f;
        canvas.drawLine(MARGIN_LEFT + 15f, y, PAGE_WIDTH - MARGIN_RIGHT - 15f, y, linePaint);
        y += 24f;

        Paint noticePaint = new Paint(bodyPaint);
        noticePaint.setTextSize(8.2f);
        noticePaint.setColor(Color.parseColor("#4A5568"));
        String[] notice = {
                "Scope of this report",
                "One static load case. Check support conditions, loads and material properties against the model.",
                "No design approval or professional certification is issued by the software."
        };

        for (int i = 0; i < notice.length; i++) {
            if (i == 0) {
                noticePaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));
                noticePaint.setColor(Color.parseColor("#1A237E"));
            } else {
                noticePaint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.NORMAL));
                noticePaint.setColor(Color.parseColor("#4A5568"));
            }
            float lineWidth = noticePaint.measureText(notice[i]);
            canvas.drawText(notice[i], (PAGE_WIDTH - lineWidth) / 2f, y, noticePaint);
            y += 14f;
        }

        finishPage(document, canvas);
        document.finishPage(page);
    }

    private static String source(StructuralBeamDatParser.ParseResult result) {
        return result.fromCalculix ? "CalculiX, last DAT displacement block" : "Direct stiffness model";
    }

    private static String forceSource(StructuralBeamDatParser.ParseResult result) {
        if (result.forces == null || result.forces.isEmpty()) return "Unavailable";
        if (result.supplementalForces) return "Independent direct stiffness model";
        return result.fromCalculix ? "CalculiX section output" : "Direct stiffness model";
    }

    private void paragraph(PageContext ctx, String text) {
        ctx.ensureSpace(36f);
        ctx.y = drawWrappedText(ctx, text, MARGIN_LEFT, USABLE_WIDTH, 12f, bodyPaint) + 8f;
    }

    private void drawScope(PageContext ctx, StructuralBeamDatParser.ParseResult result) {
        drawSectionTitle(ctx, "1. ANALYSIS METHOD");
        paragraph(ctx, "The analysis uses the loads in section 3 as entered. No additional combinations or safety factors were applied. " +
                "Nodal displacements come from " + source(result) + ".");
        if (result.fromCalculix) {
            paragraph(ctx, "For beams, the B31 rectangular equivalent preserves area and in-plane bending inertia. " +
                    "Other properties, including torsion and weak-axis stiffness, may differ from the original profile.");
        }
    }

    private void drawChapter2_ModelDefinition(PageContext ctx, StructuralModel model) {
        drawSectionTitle(ctx, "2. FINITE ELEMENT MODEL DEFINITION & EXPANDED PHYSICAL PROPERTIES");

        // Collect unique materials and sections
        Map<String, MaterialInfo> uniqueMaterials = new HashMap<>();
        Map<String, SectionInfo> uniqueSections = new HashMap<>();

        if (model.customMaterials != null) {
            for (StructuralModel.CustomMaterial cm : model.customMaterials) {
                if (cm.name != null && !cm.name.trim().isEmpty() && !uniqueMaterials.containsKey(cm.name)) {
                    uniqueMaterials.put(cm.name, getMaterialProps(model, cm.name));
                }
            }
        }
        if (model.elements != null) {
            for (StructuralModel.Element e : model.elements) {
                if (e.materialName != null && !uniqueMaterials.containsKey(e.materialName)) {
                    uniqueMaterials.put(e.materialName, getMaterialProps(model, e.materialName));
                }
                if (e.sectionName != null && !uniqueSections.containsKey(e.sectionName)) {
                    uniqueSections.put(e.sectionName, getSectionProps(e.sectionName));
                }
            }
        }
        if (model.panels != null) {
            for (StructuralModel.Panel p : model.panels) {
                if (p.materialName != null && !uniqueMaterials.containsKey(p.materialName)) {
                    uniqueMaterials.put(p.materialName, getMaterialProps(model, p.materialName));
                }
            }
        }
        // 2.1 Material Properties Table
        drawSubSectionTitle(ctx, "2.1 Material Constitutive Database & Mechanical Properties");
        String[] matHeaders = {"Material Name", "E (GPa)", "G (GPa)", "Poisson ν", "Density ρ (kg/m³)", "Fy / f'c (MPa)", "Fu (MPa)"};
        float[] matWidths = {139f, 60f, 60f, 55f, 90f, 60f, 55f}; // Sum = 519f
        ctx.y = drawTableHeader(ctx, matHeaders, matWidths);

        for (MaterialInfo m : uniqueMaterials.values()) {
            ctx.ensureSpace(14f);
            String[] row = {
                    m.name,
                    String.format(Locale.US, "%.1f", m.E_GPa),
                    String.format(Locale.US, "%.1f", m.G_GPa),
                    String.format(Locale.US, "%.2f", m.nu),
                    String.format(Locale.US, "%.0f", m.rho_kg_m3),
                    value(m.strength_MPa),
                    value(m.fu_MPa)
            };
            ctx.y = drawTableRow(ctx, row, matWidths);
        }
        ctx.y += 14f;

        if (!uniqueSections.isEmpty()) {
            // 2.2 Expanded Cross-Section Geometric & Torsional Properties Table (Industry Standard)
            drawSubSectionTitle(ctx, "2.2 Expanded Cross-Section Geometric, Plastic & Torsional Properties");
            String[] secHeaders = {"Section", "Area (cm²)", "I33 (cm⁴)", "I22 (cm⁴)", "S33 (cm³)", "S22 (cm³)", "Z33 (cm³)", "Z22 (cm³)", "J (cm⁴)", "Cw (cm⁶)", "r33/r22 (cm)"};
            float[] secWidths = {79f, 44f, 44f, 44f, 44f, 44f, 44f, 44f, 44f, 44f, 44f}; // Sum = 519f
            ctx.y = drawTableHeader(ctx, secHeaders, secWidths);

            for (SectionInfo s : uniqueSections.values()) {
                ctx.ensureSpace(14f);
                String[] row = {
                        s.name,
                        String.format(Locale.US, "%.1f", s.A_cm2),
                        String.format(Locale.US, "%.0f", s.Iz_cm4),
                        String.format(Locale.US, "%.0f", s.Iy_cm4),
                        String.format(Locale.US, "%.1f", s.Sz_cm3),
                        String.format(Locale.US, "%.1f", s.Sy_cm3),
                        String.format(Locale.US, "%.1f", s.Zz_cm3),
                        String.format(Locale.US, "%.1f", s.Zy_cm3),
                        String.format(Locale.US, "%.1f", s.J_cm4),
                        String.format(Locale.US, "%.0f", s.Cw_cm6),
                        String.format(Locale.US, "%.1f/%.1f", s.r33_cm, s.r22_cm)
                };
                ctx.y = drawTableRow(ctx, row, secWidths);
            }
            ctx.y += 14f;

        }
        // 2.3 Joint Coordinates & Boundary Restraints
        if (model.nodes != null && !model.nodes.isEmpty()) {
            drawSubSectionTitle(ctx, "2.3 Nodal Geometry & Boundary Restraint Conditions");
            String[] nodeHeaders = {"Joint ID", "X Coord (m)", "Y Coord (m)", "Z Coord (m)", "Restraint Condition / Active DOFs"};
            float[] nodeWidths = {65f, 95f, 95f, 95f, 169f}; // Sum = 519f
            ctx.y = drawTableHeader(ctx, nodeHeaders, nodeWidths);

            boolean hasPlatePanels = false;
            if (model.panels != null) {
                for (StructuralModel.Panel p : model.panels) {
                    if (p.elementType != null && (p.elementType.equalsIgnoreCase("S4R") || p.elementType.equalsIgnoreCase("S4") || p.elementType.equalsIgnoreCase("SLAB"))) {
                        hasPlatePanels = true;
                        break;
                    }
                }
            }

            for (StructuralModel.Node node : model.nodes) {
                ctx.ensureSpace(14f);
                String supportStr;
                if (node.supportType == null || node.supportType == StructuralModel.SupportType.FREE) {
                    supportStr = "Free Joint (6 DOFs Active)";
                } else if (node.supportType == StructuralModel.SupportType.FIXED) {
                    supportStr = hasPlatePanels ? "Fixed Edge (w=Uz=0, θx=0, θy=0)" : "Fixed Base (Ux,Uy,Uz,Rx,Ry,Rz = 0)";
                } else if (node.supportType == StructuralModel.SupportType.PINNED) {
                    supportStr = hasPlatePanels ? "Pinned Support (w=Uz=0)" : "Pinned Support (Ux,Uy,Uz = 0)";
                } else if (node.supportType == StructuralModel.SupportType.ROLLER) {
                    supportStr = hasPlatePanels ? "Simple / Roller Support (w=Uz=0)" : "Roller Support (Uy = 0)";
                } else {
                    supportStr = node.supportType.toString();
                }

                String[] row = {
                        String.valueOf(node.id),
                        String.format(Locale.US, "%.3f", node.x),
                        String.format(Locale.US, "%.3f", node.y),
                        String.format(Locale.US, "%.3f", node.z),
                        supportStr
                };
                ctx.y = drawTableRow(ctx, row, nodeWidths);
            }
            ctx.y += 14f;
        }

        // 2.4 Frame Element Topology
        if (model.elements != null && !model.elements.isEmpty()) {
            drawSubSectionTitle(ctx, "2.4 Frame Member Topology, Connectivity & Clear Spans");
            String[] elemHeaders = {"Member ID", "Joint I", "Joint J", "Length (m)", "Assigned Section", "Assigned Material", "Releases"};
            float[] elemWidths = {60f, 50f, 50f, 65f, 114f, 120f, 60f}; // Sum = 519f
            ctx.y = drawTableHeader(ctx, elemHeaders, elemWidths);

            Map<Integer, StructuralModel.Node> nodeMap = new HashMap<>();
            for (StructuralModel.Node n : model.nodes) nodeMap.put(n.id, n);

            for (StructuralModel.Element elem : model.elements) {
                ctx.ensureSpace(14f);
                StructuralModel.Node n1 = nodeMap.get(elem.node1Id);
                StructuralModel.Node n2 = nodeMap.get(elem.node2Id);
                double length = (n1 != null && n2 != null) ? Math.sqrt(Math.pow(n2.x - n1.x, 2) + Math.pow(n2.y - n1.y, 2) + Math.pow(n2.z - n1.z, 2)) : 0.0;

                // Build release description from element data
                String releaseStr = "Continuous";
                if (elem.releaseStart != null && elem.releaseStart.hasAnyRelease() ||
                    elem.releaseEnd != null && elem.releaseEnd.hasAnyRelease()) {
                    StringBuilder relSb = new StringBuilder();
                    if (elem.releaseStart != null && elem.releaseStart.hasAnyRelease()) {
                        relSb.append("I:");
                        if (elem.releaseStart.m33Released) {
                            relSb.append("M33");
                            if (elem.releaseStart.m33Stiffness > 0) relSb.append("*");
                        }
                        if (elem.releaseStart.m22Released) relSb.append(",M22");
                        if (elem.releaseStart.m11Released) relSb.append(",T");
                    }
                    if (elem.releaseEnd != null && elem.releaseEnd.hasAnyRelease()) {
                        if (relSb.length() > 0) relSb.append(" ");
                        relSb.append("J:");
                        if (elem.releaseEnd.m33Released) {
                            relSb.append("M33");
                            if (elem.releaseEnd.m33Stiffness > 0) relSb.append("*");
                        }
                        if (elem.releaseEnd.m22Released) relSb.append(",M22");
                        if (elem.releaseEnd.m11Released) relSb.append(",T");
                    }
                    releaseStr = relSb.toString();
                }

                String[] row = {
                        String.valueOf(elem.id),
                        String.valueOf(elem.node1Id),
                        String.valueOf(elem.node2Id),
                        String.format(Locale.US, "%.3f", length),
                        elem.sectionName != null ? elem.sectionName : "HEB200",
                        elem.materialName != null ? elem.materialName : "Structural Steel A36",
                        releaseStr
                };
                ctx.y = drawTableRow(ctx, row, elemWidths);
            }
            ctx.y += 14f;
        }

        // 2.5 2D Planar Panels
        if (model.panels != null && !model.panels.isEmpty()) {
            drawSubSectionTitle(ctx, "2.5 Planar 2D Panels (Slabs / Shells / Shear Walls)");
            String[] panelHeaders = {"Panel ID", "FE Formulation", "Boundary Joints", "Thickness", "Material"};
            float[] panelWidths = {65f, 105f, 140f, 95f, 114f}; // Sum = 519f
            ctx.y = drawTableHeader(ctx, panelHeaders, panelWidths);

            for (StructuralModel.Panel p : model.panels) {
                ctx.ensureSpace(14f);
                StringBuilder nodesStr = new StringBuilder();
                for (int i = 0; i < p.nodeIds.size(); i++) {
                    nodesStr.append(p.nodeIds.get(i));
                    if (i < p.nodeIds.size() - 1) nodesStr.append("-");
                }
                String[] row = {
                        String.valueOf(p.id),
                        p.elementType,
                        nodesStr.toString(),
                        String.format(Locale.US, "%.2f cm", p.thickness * 100.0),
                        p.materialName
                };
                ctx.y = drawTableRow(ctx, row, panelWidths);
            }
            ctx.y += 14f;
        }
    }

    private void drawChapter3_LoadingSchemes(PageContext ctx, StructuralModel model) {
        drawSectionTitle(ctx, "3. APPLIED LOADS");

        if (model.loads.isEmpty() && !FrameAnalysisEngine.hasMemberLoads(model)) {
            paragraph(ctx, "No external forces or moments were defined.");
        }
        if (model.loads != null && !model.loads.isEmpty()) {
            drawSubSectionTitle(ctx, "3.1 Concentrated Joint Applied Loads");
            String[] loadHeaders = {"Joint ID", "Fx Action (kN)", "Fy Action (kN)", "Fz Action (kN)", "Resultant (kN)", "Mz (kN·m)"};
            float[] loadWidths = {65f, 85f, 85f, 85f, 85f, 114f}; // Sum = 519f
            ctx.y = drawTableHeader(ctx, loadHeaders, loadWidths);

            for (StructuralModel.Load l : model.loads) {
                ctx.ensureSpace(14f);
                double fx_kN = l.fx / 1000.0;
                double fy_kN = l.fy / 1000.0;
                double fz_kN = l.fz / 1000.0;
                double res_kN = Math.sqrt(fx_kN * fx_kN + fy_kN * fy_kN + fz_kN * fz_kN);

                String[] row = {
                        String.valueOf(l.nodeId),
                        value(fx_kN),
                        value(fy_kN),
                        value(fz_kN),
                        value(res_kN),
                        kilo(l.mz)
                };
                ctx.y = drawTableRow(ctx, row, loadWidths);
            }
            ctx.y += 14f;
        }

        // 3.2 Member Concentrated Point Loads & Moments on Span
        Map<Integer, Double> elemLengths = new HashMap<>();
        Map<Integer, StructuralModel.Node> nodeMap = new HashMap<>();
        if (model.nodes != null) {
            for (StructuralModel.Node n : model.nodes) nodeMap.put(n.id, n);
        }
        if (model.elements != null) {
            for (StructuralModel.Element e : model.elements) {
                StructuralModel.Node n1 = nodeMap.get(e.node1Id);
                StructuralModel.Node n2 = nodeMap.get(e.node2Id);
                double L = (n1 != null && n2 != null) ? Math.hypot(n2.x - n1.x, Math.hypot(n2.y - n1.y, n2.z - n1.z)) : 1.0;
                elemLengths.put(e.id, Math.max(L, 0.001));
            }
        }

        List<StructuralModel.ElementPointLoad> allPtLoads = new ArrayList<>();
        if (model.elementPointLoads != null) allPtLoads.addAll(model.elementPointLoads);
        if (model.elements != null) {
            for (StructuralModel.Element e : model.elements) {
                if (e.pointLoads != null) allPtLoads.addAll(e.pointLoads);
            }
        }

        if (!allPtLoads.isEmpty()) {
            drawSubSectionTitle(ctx, "3.2 Member Concentrated Point Loads & Moments on Span");
            String[] ptHeaders = {"Member ID", "Span Position", "Fy Load (kN)", "Fx Load (kN)", "Mz Moment (kN·m)", "Axes"};
            float[] ptWidths = {65f, 90f, 90f, 90f, 94f, 90f}; // Sum = 519f
            ctx.y = drawTableHeader(ctx, ptHeaders, ptWidths);

            for (StructuralModel.ElementPointLoad pl : allPtLoads) {
                ctx.ensureSpace(14f);
                double L = elemLengths.getOrDefault(pl.elementId, 1.0);
                double posM = pl.position * L;
                String[] row = {
                        String.valueOf(pl.elementId),
                        String.format(Locale.US, "%.2fL (%.2f m)", pl.position, posM),
                        String.format(Locale.US, "%+.2f", pl.fy / 1000.0),
                        String.format(Locale.US, "%+.2f", pl.fx / 1000.0),
                        String.format(Locale.US, "%+.2f", pl.mz / 1000.0),
                        "Local"
                };
                ctx.y = drawTableRow(ctx, row, ptWidths);
            }
            ctx.y += 14f;
        }

        // 3.3 Member Distributed Loads on Span (Uniform & Variable Trapezoidal)
        List<StructuralModel.ElementDistLoad> allDistLoads = new ArrayList<>();
        if (model.elementDistLoads != null) allDistLoads.addAll(model.elementDistLoads);
        if (model.elements != null) {
            for (StructuralModel.Element e : model.elements) {
                if (e.distLoads != null) allDistLoads.addAll(e.distLoads);
            }
        }

        if (!allDistLoads.isEmpty()) {
            drawSubSectionTitle(ctx, "3.3 Member Distributed Span Loads (Uniform & Variable Trapezoidal)");
            float[] widths = {60, 95, 91, 91, 91, 91};
            ctx.y = drawTableHeader(ctx, new String[]{"Member", "Interval (x/L)", "wy1 (kN/m)", "wy2 (kN/m)", "wx1 (kN/m)", "wx2 (kN/m)"}, widths);
            for (StructuralModel.ElementDistLoad dl : allDistLoads) {
                ctx.ensureSpace(14);
                ctx.y = drawTableRow(ctx, new String[]{String.valueOf(dl.elementId),
                        String.format(Locale.US, "%.3f - %.3f", dl.startPos, dl.endPos),
                        kilo(dl.w1), kilo(dl.w2), kilo(dl.wx1), kilo(dl.wx2)}, widths);
            }
            ctx.y += 14;
        }
    }

    private static String value(double number) {
        if (!Double.isFinite(number)) return "N/A";
        return number == 0 ? "0" : String.format(Locale.US, "%.6g", number);
    }

    private static String kilo(double number) {
        return value(number / 1000);
    }

    private void drawForceBalance(PageContext ctx, StructuralModel model) {
        drawSectionTitle(ctx, "4. SUPPORT REACTIONS AND FORCE BALANCE");
        if (!FrameAnalysisEngine.supportsIndependentCheck(model)) {
            paragraph(ctx, "No compatible direct stiffness model is available. Reaction forces and balance were not evaluated.");
            return;
        }
        FrameAnalysisEngine.AnalysisOutput a = FrameAnalysisEngine.analyze(model);
        if (a.parseResult.error != null || a.reactions.isEmpty()) {
            paragraph(ctx, "Reactions and force balance unavailable. " +
                    (a.parseResult.error != null ? a.parseResult.error : "No support reactions were returned."));
            return;
        }
        paragraph(ctx, "The direct stiffness model provides the reactions below. Each residual is the sum of applied and reaction forces. " +
                "The tolerance in N is 1e-6 plus 1e-8 times the larger absolute force total. This check covers translations only.");
        float[] widths = {55, 112, 112, 122, 118};
        ctx.y = drawTableHeader(ctx, new String[]{"Axis", "Applied (kN)", "Reaction (kN)", "Residual (N)", "Force balance"}, widths);
        double[] applied = {a.sumAppliedFx, a.sumAppliedFy, a.sumAppliedFz};
        double[] reacted = {a.sumReactRx, a.sumReactRy, a.sumReactRz};
        for (int i = 0; i < 3; i++) {
            ctx.y = drawTableRow(ctx, new String[]{String.valueOf("XYZ".charAt(i)), kilo(applied[i]), kilo(reacted[i]),
                    String.format(Locale.US, "%+.5e", applied[i] + reacted[i]),
                    FrameAnalysisEngine.AnalysisOutput.balanced(applied[i], reacted[i]) ? "BALANCED" : "REVIEW"}, widths);
        }
        ctx.y += 12;
        float[] supports = {45, 79, 79, 79, 79, 79, 79};
        ctx.y = drawTableHeader(ctx, new String[]{"Node", "Rx (kN)", "Ry (kN)", "Rz (kN)", "Mx (kN·m)", "My (kN·m)", "Mz (kN·m)"}, supports);
        for (StructuralModel.Node node : model.nodes) {
            double[] r = a.reactions.get(node.id);
            if (r == null) continue;
            String[] row = new String[7];
            row[0] = String.valueOf(node.id);
            for (int i = 0; i < 6; i++) row[i+1] = i < r.length ? kilo(r[i]) : "N/A";
            ctx.y = drawTableRow(ctx, row, supports);
        }
        ctx.y += 18;
    }

    private void drawDisplacements(PageContext ctx, StructuralModel model, StructuralBeamDatParser.ParseResult result) {
        drawSectionTitle(ctx, "5. NODAL DISPLACEMENTS");
        paragraph(ctx, "Source: " + source(result) + ". Units in mm. N/A indicates a missing result.");
        Map<Integer, StructuralBeamDatParser.NodeDisplacement> disp = new HashMap<>();
        for (StructuralBeamDatParser.NodeDisplacement d : result.displacements) disp.put(d.nodeId, d);
        float[] widths = {67, 113, 113, 113, 113};
        ctx.y = drawTableHeader(ctx, new String[]{"Joint", "Ux (mm)", "Uy (mm)", "Uz (mm)", "|U| (mm)"}, widths);
        Map<Integer, StructuralModel.Node> nodes = new HashMap<>();
        for (StructuralModel.Node node : model.nodes) {
            nodes.put(node.id, node);
            StructuralBeamDatParser.NodeDisplacement d = disp.get(node.id);
            String[] row = {String.valueOf(node.id), "N/A", "N/A", "N/A", "N/A"};
            if (d != null) {
                row[1] = value(d.ux * 1000);
                row[2] = value(d.uy * 1000);
                row[3] = value(d.uz * 1000);
                row[4] = value(Math.hypot(Math.hypot(d.ux, d.uy), d.uz) * 1000);
            }
            ctx.y = drawTableRow(ctx, row, widths);
        }
        ctx.y += 16;
        StructuralSystemType type = classifyStructure(model);
        if (type != StructuralSystemType.MULTI_STORY_FRAME && type != StructuralSystemType.PORTAL_FRAME) return;
        boolean first = true;
        float[] drift = {85, 85, 115, 115, 119};
        for (StructuralModel.Element e : model.elements) {
            StructuralModel.Node i = nodes.get(e.node1Id), j = nodes.get(e.node2Id);
            if (i == null || j == null || Math.abs(i.x-j.x) > 1e-6 || Math.abs(i.z-j.z) > 1e-6) continue;
            if (i.y > j.y) {
                StructuralModel.Node tmp = i;
                i = j;
                j = tmp;
            }
            double h = j.y - i.y;
            if (h <= 0 || !disp.containsKey(i.id) || !disp.containsKey(j.id)) continue;
            if (first) {
                drawSubSectionTitle(ctx, "Relative lateral displacement of vertically aligned joints");
                ctx.y = drawTableHeader(ctx, new String[]{"Lower", "Upper", "Height (m)", "Delta X (mm)", "|Delta X|/h (%)"}, drift);
                first = false;
            }
            double delta = disp.get(j.id).ux - disp.get(i.id).ux;
            ctx.y = drawTableRow(ctx, new String[]{String.valueOf(i.id), String.valueOf(j.id), value(h),
                    value(delta * 1000), value(Math.abs(delta) * 100 / h)}, drift);
        }
    }

    private void drawActions(PageContext ctx, StructuralModel model, StructuralBeamDatParser.ParseResult result) {
        drawSectionTitle(ctx, "6. MEMBER AND PANEL RESULTS");
        if (!model.panels.isEmpty()) {
            if (result.panelForces.isEmpty()) paragraph(ctx, "Panel forces unavailable.");
            else paragraph(ctx, "Panel results come from the independent direct stiffness model at the element center.");
            for (boolean membrane : new boolean[]{false, true}) {
                boolean first = true;
                float[] widths = {71, 112, 112, 112, 112};
                for (StructuralBeamDatParser.PanelForces p : result.panelForces) {
                    if (membrane != FrameAnalysisEngine.isMembrane(p.panelType)) continue;
                    if (first) {
                        String[] headers = membrane
                                ? new String[]{"Panel", "Sx (MPa)", "Sy (MPa)", "Txy (MPa)", "Mises (MPa)"}
                                : new String[]{"Panel", "Mx (kN·m/m)", "My (kN·m/m)", "Mxy (kN·m/m)", "|Q| (kN/m)"};
                        ctx.y = drawTableHeader(ctx, headers, widths);
                        first = false;
                    }
                    String id = String.valueOf(p.panelId);
                    String[] row = membrane
                            ? new String[]{id, value(p.sigmaX), value(p.sigmaY), value(p.tauXY), value(p.sigmaVM)}
                            : new String[]{id, value(p.Mx), value(p.My), value(p.Mxy), value(p.Vmax)};
                    ctx.y = drawTableRow(ctx, row, widths);
                }
                if (!first) ctx.y += 12;
            }
        }
        if (model.elements.isEmpty()) return;
        paragraph(ctx, "Member actions: " + forceSource(result) + ".");
        if (result.forces == null || result.forces.isEmpty()) return;
        if (result.fromCalculix && !result.supplementalForces) {
            float[] widths = {54, 39, 71, 71, 71, 71, 71, 71};
            ctx.y = drawTableHeader(ctx, new String[]{"Member", "IP", "N (kN)", "V2 (kN)", "V3 (kN)",
                    "M1 (kN·m)", "M2 (kN·m)", "M3 (kN·m)"}, widths);
            for (StructuralBeamDatParser.SectionForces f : result.forces) {
                ctx.y = drawTableRow(ctx, new String[]{String.valueOf(f.elementId), String.valueOf(f.integrationPoint),
                        kilo(f.N), kilo(f.V2), kilo(f.V3), kilo(f.M1), kilo(f.M2), kilo(f.M3)}, widths);
            }
            return;
        }
        paragraph(ctx, "Local cuts include both sides of point loads and couples, load boundaries and interior extrema. " +
                "The coordinate x starts at joint I. Axial tension is positive. The bending convention uses dM/dx = -V.");
        Map<Integer, StructuralModel.Node> nodes = new HashMap<>();
        for (StructuralModel.Node n : model.nodes) nodes.put(n.id, n);
        Map<Integer, StructuralBeamDatParser.SectionForces> forces = new HashMap<>();
        for (StructuralBeamDatParser.SectionForces f : result.forces) forces.put(f.elementId, f);
        List<String[]> summary = new ArrayList<>();
        float[] widths = {68, 106, 115, 115, 115};
        ctx.y = drawTableHeader(ctx, new String[]{"Member", "x (m)", "N (kN)", "V (kN)", "M (kN·m)"}, widths);
        for (StructuralModel.Element e : model.elements) {
            StructuralModel.Node i = nodes.get(e.node1Id), j = nodes.get(e.node2Id);
            StructuralBeamDatParser.SectionForces f = forces.get(e.id);
            if (i == null || j == null || f == null) {
                ctx.y = drawTableRow(ctx, new String[]{String.valueOf(e.id), "N/A", "N/A", "N/A", "N/A"}, widths);
                continue;
            }
            double length = Math.hypot(j.x - i.x, j.y - i.y);
            List<MemberActions.Cut> stations = MemberActions.stations(model, e, f, length);
            double n = 0, v = 0, m = 0;
            for (int k = 0; k < stations.size(); k++) {
                MemberActions.Cut c = stations.get(k);
                String side = !c.right ? " left" : k > 0 && stations.get(k-1).x == c.x ? " right" : "";
                ctx.y = drawTableRow(ctx, new String[]{String.valueOf(e.id), value(c.x) + side,
                        kilo(c.n), kilo(c.v), kilo(c.m)}, widths);
                n = Math.max(n, Math.abs(c.n));
                v = Math.max(v, Math.abs(c.v));
                m = Math.max(m, Math.abs(c.m));
            }
            SectionInfo s = getSectionProps(e.sectionName);
            double bound = n / (100 * s.A_cm2) + m / s.Sz_cm3;
            summary.add(new String[]{String.valueOf(e.id), kilo(n), kilo(v), kilo(m),
                    e.sectionName == null || "Standard Beam Section".equals(s.type) ? "N/A" : value(bound)});
        }
        ctx.y += 18;
        if (!model.panels.isEmpty() || summary.isEmpty()) return;
        drawSectionTitle(ctx, "7. ELASTIC SECTION DEMANDS");
        paragraph(ctx, "Absolute maxima at the reported cuts. The last column bounds the elastic normal stress using " +
                "max |N| / A + max |M| / S33. These maxima may occur at different locations. " +
                "This gross-section estimate excludes cracking, reinforcement, local effects, buckling and strength factors.");
        float[] cols = {62, 102, 102, 102, 151};
        ctx.y = drawTableHeader(ctx, new String[]{"Member", "|N| (kN)", "|V| (kN)", "|M| (kN·m)", "Stress bound (MPa)"}, cols);
        for (String[] row : summary) ctx.y = drawTableRow(ctx, row, cols);
    }

    private void drawSummary(PageContext ctx, StructuralBeamDatParser.ParseResult result) {
        ctx.y += 18;
        ctx.ensureSpace(112);
        drawSectionTitle(ctx, "RESULT SUMMARY");
        StructuralBeamDatParser.NodeDisplacement peak = null;
        double max = -1;
        for (StructuralBeamDatParser.NodeDisplacement d : result.displacements) {
            double u = Math.hypot(Math.hypot(d.ux, d.uy), d.uz);
            if (u > max) {
                peak = d;
                max = u;
            }
        }
        if (peak != null) {
            paragraph(ctx, "Maximum reported nodal displacement: " + value(max * 1000) + " mm at node " + peak.nodeId +
                    ". Source: " + source(result) + ".");
        }
        paragraph(ctx, "Check the modeled supports, load combinations, section capacities and allowable deflections for the project. " +
                "This report describes one elastic response and does not establish code compliance.");
    }

    private void drawSectionTitle(PageContext ctx, String title) {
        ctx.ensureSpace(64f);
        ctx.canvas.drawText(title, MARGIN_LEFT, ctx.y, headerPaint);
        ctx.y += 5f;
        ctx.canvas.drawLine(MARGIN_LEFT, ctx.y, PAGE_WIDTH - MARGIN_RIGHT, ctx.y, linePaint);
        ctx.y += 14f;
    }

    private void drawSubSectionTitle(PageContext ctx, String subTitle) {
        ctx.ensureSpace(46f);
        ctx.canvas.drawText(subTitle, MARGIN_LEFT, ctx.y, subHeaderPaint);
        ctx.y += 12f;
    }

    private static Paint fitCell(String text, float width, Paint paint) {
        float measured = paint.measureText(text);
        if (measured <= width) return paint;
        Paint small = new Paint(paint);
        small.setTextScaleX(paint.getTextScaleX() * width / measured);
        return small;
    }

    private float drawTableHeader(PageContext ctx, String[] headers, float[] colWidths) {
        ctx.ensureSpace(30);
        ctx.columnHeaders = headers;
        ctx.columnWidths = colWidths;
        ctx.headerPage = ctx.page;
        float rowHeight = 15f;
        float x = MARGIN_LEFT;
        Paint headerBg = new Paint();
        headerBg.setColor(Color.parseColor("#1A237E")); // Dark navy
        ctx.canvas.drawRect(x, ctx.y - 10f, x + sumArray(colWidths), ctx.y + rowHeight - 6f, headerBg);
        for (int i = 0; i < headers.length && i < colWidths.length; i++) {
            Paint paint = fitCell(headers[i], colWidths[i] - 6f, tableHeaderPaint);
            ctx.canvas.drawText(headers[i], x + 3.5f, ctx.y + 2f, paint);
            x += colWidths[i];
        }
        return ctx.y + rowHeight;
    }

    private float drawTableRow(PageContext ctx, String[] values, float[] colWidths) {
        ctx.ensureSpace(14);
        if (ctx.headerPage != ctx.page && ctx.columnWidths == colWidths) {
            ctx.y = drawTableHeader(ctx, ctx.columnHeaders, colWidths);
        }
        float rowHeight = 13.5f;
        float x = MARGIN_LEFT;
        Paint rowBg = new Paint();
        int rowIndex = (int) ((ctx.y - MARGIN_TOP) / rowHeight);
        rowBg.setColor(rowIndex % 2 == 0 ? Color.parseColor("#F8F9FA") : Color.WHITE);
        ctx.canvas.drawRect(x, ctx.y - 9f, x + sumArray(colWidths), ctx.y + rowHeight - 7f, rowBg);
        ctx.canvas.drawLine(x, ctx.y + rowHeight - 7f, x + sumArray(colWidths), ctx.y + rowHeight - 7f, linePaint);

        for (int i = 0; i < values.length && i < colWidths.length; i++) {
            String text = values[i];
            if (text == null) text = "N/A";
            float maxWidth = colWidths[i] - 5f;

            Paint cellPaint = tablePaint;
            if ("BALANCED".equals(text)) {
                cellPaint = passStatusPaint;
            } else if ("REVIEW".equals(text)) {
                cellPaint = failStatusPaint;
            }

            cellPaint = fitCell(text, maxWidth, cellPaint);
            ctx.canvas.drawText(text, x + 3f, ctx.y + 1.5f, cellPaint);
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
                    ctx.ensureSpace(lineHeight + 3f);
                    ctx.canvas.drawText(currentLine.toString(), x, ctx.y, paint);
                    ctx.y += lineHeight;
                    currentLine = new StringBuilder(word);
                } else {
                    ctx.ensureSpace(lineHeight + 3f);
                    ctx.canvas.drawText(word, x, ctx.y, paint);
                    ctx.y += lineHeight;
                }
            }
        }
        if (currentLine.length() > 0) {
            ctx.ensureSpace(lineHeight + 3f);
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

    public enum StructuralSystemType {
        MULTI_STORY_FRAME("Multi-Story Building Frame"),
        PORTAL_FRAME("Single-Story Portal Frame"),
        PLANE_TRUSS("Plane Truss Framework"),
        BEAM_STRUCTURE("Continuous / Cantilever Beam System"),
        PLATE_SHELL_STRUCTURE("Plate & Shell 2D Surface (S4R)"),
        SHEAR_WALL_PANEL("Shear Wall Panel (CPS4)");

        public final String description;
        StructuralSystemType(String desc) {
            this.description = desc;
        }
    }

    public static StructuralSystemType classifyStructure(StructuralModel model) {
        if (model == null || model.nodes == null || model.nodes.isEmpty()) {
            return StructuralSystemType.BEAM_STRUCTURE;
        }

        if (model.panels != null && !model.panels.isEmpty()) {
            boolean isWall = false;
            for (StructuralModel.Panel p : model.panels) {
                if ("CPS4".equalsIgnoreCase(p.elementType) || "CPE4".equalsIgnoreCase(p.elementType)) {
                    isWall = true;
                    break;
                }
            }
            return isWall ? StructuralSystemType.SHEAR_WALL_PANEL : StructuralSystemType.PLATE_SHELL_STRUCTURE;
        }

        if (model.elements == null || model.elements.isEmpty()) {
            return StructuralSystemType.BEAM_STRUCTURE;
        }

        double minY = Double.MAX_VALUE, maxY = -Double.MAX_VALUE;
        for (StructuralModel.Node n : model.nodes) {
            if (n.y < minY) minY = n.y;
            if (n.y > maxY) maxY = n.y;
        }
        double totalHeight = maxY - minY;
        if (totalHeight < 0.15) {
            return StructuralSystemType.BEAM_STRUCTURE;
        }

        Map<Integer, StructuralModel.Node> nodeMap = new HashMap<>();
        for (StructuralModel.Node n : model.nodes) {
            nodeMap.put(n.id, n);
        }

        int verticalCols = 0;
        int horizontalBeams = 0;
        int diagonalMembers = 0;

        for (StructuralModel.Element e : model.elements) {
            StructuralModel.Node n1 = nodeMap.get(e.node1Id);
            StructuralModel.Node n2 = nodeMap.get(e.node2Id);
            if (n1 == null || n2 == null) continue;

            double dx = Math.abs(n2.x - n1.x);
            double dy = Math.abs(n2.y - n1.y);
            double len = Math.hypot(dx, dy);
            if (len < 1e-4) continue;

            if (dx < 0.20 * len && dy >= 0.70 * len) {
                verticalCols++;
            } else if (dy < 0.20 * len && dx >= 0.70 * len) {
                horizontalBeams++;
            } else if (dx >= 0.20 * len && dy >= 0.20 * len) {
                diagonalMembers++;
            }
        }

        List<Double> clusteredLevels = clusterStoryElevations(model.nodes, 0.15);
        int numLevels = clusteredLevels.size();

        if (diagonalMembers >= 2 && (verticalCols == 0 || diagonalMembers > verticalCols)) {
            return StructuralSystemType.PLANE_TRUSS;
        }

        if (verticalCols >= 2 && numLevels >= 3) {
            return StructuralSystemType.MULTI_STORY_FRAME;
        }

        if (verticalCols >= 2 && numLevels == 2) {
            return StructuralSystemType.PORTAL_FRAME;
        }

        if (diagonalMembers > 0) {
            return StructuralSystemType.PLANE_TRUSS;
        }

        if (verticalCols > 0) {
            return StructuralSystemType.PORTAL_FRAME;
        }

        return StructuralSystemType.BEAM_STRUCTURE;
    }

    public static List<Double> clusterStoryElevations(List<StructuralModel.Node> nodes, double tolerance) {
        java.util.TreeSet<Double> sortedY = new java.util.TreeSet<>();
        if (nodes != null) {
            for (StructuralModel.Node n : nodes) {
                sortedY.add(n.y);
            }
        }

        List<Double> clusters = new ArrayList<>();
        for (Double y : sortedY) {
            if (clusters.isEmpty()) {
                clusters.add(y);
            } else {
                double last = clusters.get(clusters.size() - 1);
                if (Math.abs(y - last) > tolerance) {
                    clusters.add(y);
                }
            }
        }
        return clusters;
    }
}
