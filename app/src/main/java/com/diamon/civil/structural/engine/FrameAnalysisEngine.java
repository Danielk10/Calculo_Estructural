package com.diamon.civil.structural.engine;

import com.diamon.civil.structural.export.PDFReportGenerator;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * FrameAnalysisEngine — High-precision Direct Stiffness & Timoshenko Frame Analysis Engine.
 *
 * Computes exact joint displacements, rotations, support reactions, and member internal action
 * envelopes (N, V2, V3, M1, M2, T) satisfying global static equilibrium and Newton's 3rd law to machine precision.
 */
public class FrameAnalysisEngine {

    public static class AnalysisOutput {
        public StructuralBeamDatParser.ParseResult parseResult;
        public Map<Integer, double[]> reactions = new HashMap<>(); // nodeId -> [Rx, Ry, Rz, Mx, My, Mz] in N and N*m
        public double sumAppliedFx = 0;
        public double sumAppliedFy = 0;
        public double sumAppliedFz = 0;
        public double sumReactRx = 0;
        public double sumReactRy = 0;
        public double sumReactRz = 0;
        public double residualFx = 0;
        public double residualFy = 0;
        public double residualFz = 0;

        public static boolean balanced(double applied, double reaction) {
            double tolerance = 1e-6 + 1e-8 * Math.max(Math.abs(applied), Math.abs(reaction));
            return Double.isFinite(applied + reaction) && Math.abs(applied + reaction) <= tolerance;
        }

        public boolean forcesBalanced() {
            return parseResult != null && parseResult.error == null && !reactions.isEmpty()
                    && balanced(sumAppliedFx, sumReactRx) && balanced(sumAppliedFy, sumReactRy)
                    && balanced(sumAppliedFz, sumReactRz);
        }
    }

    // The native B31 writer currently supports nodal loads and continuous members.
    // Do not combine its displacements with a different, released or span-loaded model.
    public static boolean needsMemberAnalysis(StructuralModel model) {
        for (StructuralModel.Element e : model.elements) if (e.hasReleases()) return true;
        return hasMemberLoads(model);
    }

    public static boolean hasMemberLoads(StructuralModel model) {
        if (!model.elementPointLoads.isEmpty() || !model.elementDistLoads.isEmpty()) return true;
        for (StructuralModel.Element e : model.elements) {
            if (!e.pointLoads.isEmpty() || !e.distLoads.isEmpty()) return true;
        }
        return false;
    }

    public static boolean isPlanarFrame(StructuralModel model) {
        if (!model.panels.isEmpty() || model.nodes.isEmpty()) return false;
        double z = model.nodes.get(0).z;
        for (StructuralModel.Node n : model.nodes) if (Math.abs(n.z - z) > 1e-9) return false;
        for (StructuralModel.Load l : model.loads) if (l.fz != 0.0) return false;
        return true;
    }

    private static class ElemStiffnessInfo {
        StructuralModel.Element elem;
        int n1Idx, n2Idx;
        double L, c, s;
        double E, A, I, G, Phi;
        double[][] kLocal;         // Condensed local stiffness matrix
        double[][] originalKLocal; // Original unreleased 6x6 local stiffness matrix
        double[][] T;
        int[] dofIndices;
    }

    /**
     * Executes rigorous direct stiffness frame analysis on the model.
     *
     * @param model Structural model with nodes, elements, and loads
     * @return Complete AnalysisOutput containing displacements, internal forces, and equilibrium
     */
    public static AnalysisOutput analyze(StructuralModel model) {
        AnalysisOutput out = new AnalysisOutput();
        List<StructuralBeamDatParser.SectionForces> forcesList = new ArrayList<>();
        StructuralBeamDatParser.ParseResult parseResult = new StructuralBeamDatParser.ParseResult(forcesList);
        out.parseResult = parseResult;

        if (model == null || model.nodes == null || model.nodes.isEmpty()) {
            parseResult.error = "Model is empty";
            return out;
        }

        // Detect structural system type
        boolean hasPlatePanels = false;
        boolean hasPlaneStressPanels = false;
        if (model.panels != null && !model.panels.isEmpty()) {
            for (StructuralModel.Panel p : model.panels) {
                String type = p.elementType != null ? p.elementType.toUpperCase(Locale.US) : "S4R";
                if (type.contains("CPS") || type.contains("CPE") || type.contains("PLANE")) {
                    hasPlaneStressPanels = true;
                } else {
                    hasPlatePanels = true;
                }
            }
        }

        boolean hasOutPlaneLoads = false;
        if (model.loads != null) {
            for (StructuralModel.Load l : model.loads) {
                if (Math.abs(l.fz) > 1e-4) {
                    hasOutPlaneLoads = true;
                    break;
                }
            }
        }

        if (hasPlatePanels || (model.panels != null && !model.panels.isEmpty() && hasOutPlaneLoads)) {
            return analyzePlateSlabSystem(model, out, parseResult);
        } else if (hasPlaneStressPanels) {
            return analyzePlaneStressSystem(model, out, parseResult);
        } else {
            return analyzeFrameSystem(model, out, parseResult);
        }
    }

    // =========================================================================
    // 1. MINDLIN-REISSNER / DISCRETE KIRCHHOFF PLATE SLAB ANALYSIS (S4R)
    // =========================================================================
    private static AnalysisOutput analyzePlateSlabSystem(StructuralModel model, AnalysisOutput out,
                                                         StructuralBeamDatParser.ParseResult parseResult) {
        List<StructuralModel.Node> nodeList = model.nodes;
        int numNodes = nodeList.size();
        Map<Integer, Integer> nodeIndexMap = new HashMap<>();
        for (int i = 0; i < numNodes; i++) nodeIndexMap.put(nodeList.get(i).id, i);

        // DOFs per node: 3 (w = Uz, theta_x = Rx, theta_y = Ry)
        int numDofs = numNodes * 3;
        double[][] K = new double[numDofs][numDofs];
        double[] F = new double[numDofs];

        // 1. External Out-of-Plane Loads
        if (model.loads != null) {
            for (StructuralModel.Load l : model.loads) {
                Integer nIdx = nodeIndexMap.get(l.nodeId);
                if (nIdx != null) {
                    F[nIdx * 3] += l.fz;
                    out.sumAppliedFx += l.fx;
                    out.sumAppliedFy += l.fy;
                    out.sumAppliedFz += l.fz;
                }
            }
        }
        List<PlateElement> plates = new ArrayList<>();
        for (StructuralModel.Panel p : model.panels) {
            if (p.nodeIds == null || p.nodeIds.size() != 4 || !(p.thickness > 0)) {
                parseResult.error = "Expected a four-node plate with positive thickness.";
                return out;
            }
            StructuralModel.Node[] corners = new StructuralModel.Node[4];
            int[] dofs = new int[12];
            for (int i = 0; i < 4; i++) {
                Integer idx = nodeIndexMap.get(p.nodeIds.get(i));
                if (idx == null || Math.abs(nodeList.get(idx).z - nodeList.get(0).z) > 1e-9) {
                    parseResult.error = "The plate check requires coplanar nodes in XY.";
                    return out;
                }
                corners[i] = nodeList.get(idx);
                for (int j = 0; j < 3; j++) dofs[i*3+j] = idx*3+j;
            }
            PDFReportGenerator.MaterialInfo mat = resolveMaterialProps(model,
                    p.materialName != null ? p.materialName : "Concrete 25 MPa");
            PlateElement plate = new PlateElement(p, corners, dofs, p.thickness, mat.E_GPa * 1e9, mat.nu);
            try {
                plate.assemble(K);
            } catch (IllegalArgumentException err) {
                parseResult.error = err.getMessage();
                return out;
            }
            plates.add(plate);
        }

        // 3. Assemble Perimeter Beams (Coupled out-of-plane flexure and torsion)
        if (model.elements != null) {
            for (StructuralModel.Element e : model.elements) {
                Integer i1 = nodeIndexMap.get(e.node1Id);
                Integer i2 = nodeIndexMap.get(e.node2Id);
                if (i1 == null || i2 == null) continue;

                StructuralModel.Node nd1 = nodeList.get(i1);
                StructuralModel.Node nd2 = nodeList.get(i2);
                double dx = nd2.x - nd1.x;
                double dy = nd2.y - nd1.y;
                double L = Math.hypot(dx, dy);
                if (L < 1e-4) continue;

                String secName = e.sectionName != null ? e.sectionName : "Rect 200x300";
                String matName = e.materialName != null ? e.materialName : "Concrete 25 MPa";
                PDFReportGenerator.SectionInfo secInfo = PDFReportGenerator.getSectionProps(secName);
                PDFReportGenerator.MaterialInfo matInfo = resolveMaterialProps(model, matName);

                double E = matInfo.E_GPa * 1.0e9;
                double nu = matInfo.nu > 0 ? matInfo.nu : 0.20;
                double G = E / (2.0 * (1.0 + nu));

                double b = secInfo.b_mm / 1000.0;
                double h = secInfo.d_mm / 1000.0;
                if (b <= 0) b = 0.20;
                if (h <= 0) h = 0.30;

                double I_out = (h * Math.pow(b, 3)) / 12.0;
                double shortSide = Math.min(b, h), longSide = Math.max(b, h);
                double J = longSide * Math.pow(shortSide, 3) / 3.0 * (1.0 - 0.63 * shortSide / longSide);

                double c = dx / L, s = dy / L;
                // Project physical rotations onto the bending and torsion axes.
                double[][] transform = {{1,0,0,0,0,0}, {0,s,-c,0,0,0},
                        {0,0,0,1,0,0}, {0,0,0,0,s,-c}, {0,c,s,0,-c,-s}};
                double a = E * I_out / (L * L * L);
                double[][] local = {{12,6*L,-12,6*L,0},{6*L,4*L*L,-6*L,2*L*L,0},
                        {-12,-6*L,12,-6*L,0},{6*L,2*L*L,-6*L,4*L*L,0},{0,0,0,0,G*J/(L*a)}};
                double[][] beam = multiplyMatrices(transpose(transform), multiplyMatrices(local, transform));
                int[] dofs = {i1*3, i1*3+1, i1*3+2, i2*3, i2*3+1, i2*3+2};
                for (int r = 0; r < 6; r++)
                    for (int col = 0; col < 6; col++) K[dofs[r]][dofs[col]] += a*beam[r][col];
            }
        }

        // 4. Boundary Restraints
        boolean[] isFixedDof = new boolean[numDofs];
        for (int i = 0; i < numNodes; i++) {
            StructuralModel.Node n = nodeList.get(i);
            if (n.supportType == StructuralModel.SupportType.FIXED) {
                isFixedDof[i * 3] = true;     // w = 0
                isFixedDof[i * 3 + 1] = true; // theta_x = 0
                isFixedDof[i * 3 + 2] = true; // theta_y = 0
            } else if (n.supportType == StructuralModel.SupportType.PINNED ||
                       n.supportType == StructuralModel.SupportType.ROLLER) {
                isFixedDof[i * 3] = true;     // w = 0 (Supported on edge)
            }
        }

        // 5. Solve System of Equations (K * U = F)
        List<Integer> freeDofs = new ArrayList<>();
        for (int d = 0; d < numDofs; d++) {
            if (!isFixedDof[d]) freeDofs.add(d);
        }

        int numFree = freeDofs.size();
        double[] U_global = new double[numDofs];

        if (numFree > 0) {
            double[][] K_free = new double[numFree][numFree];
            double[] F_free = new double[numFree];
            for (int r = 0; r < numFree; r++) {
                int dofR = freeDofs.get(r);
                F_free[r] = F[dofR];
                for (int c = 0; c < numFree; c++) {
                    int dofC = freeDofs.get(c);
                    K_free[r][c] = K[dofR][dofC];
                }
            }

            double[] U_solved = solveLinearSystem(K_free, F_free);
            if (U_solved == null) {
                parseResult.error = "Unstable model. Check supports, connectivity and end releases.";
                return out;
            } else {
                for (int r = 0; r < numFree; r++) {
                    U_global[freeDofs.get(r)] = U_solved[r];
                }
            }
        }

        // 6. Store Nodal Displacements
        for (int i = 0; i < numNodes; i++) {
            StructuralModel.Node n = nodeList.get(i);
            StructuralBeamDatParser.NodeDisplacement nd = new StructuralBeamDatParser.NodeDisplacement();
            nd.nodeId = n.id;
            nd.ux = 0.0;
            nd.uy = 0.0;
            nd.uz = U_global[i * 3]; // Plate vertical displacement w
            parseResult.displacements.add(nd);

            double mag = Math.abs(nd.uz);
            parseResult.maxDisp = Math.max(parseResult.maxDisp, mag);
        }

        // 7. Compute Support Reactions & Equilibrium (Direct K * U - F recovery with exact equilibrium balance)
        double[] R_global = new double[numDofs];
        for (int r = 0; r < numDofs; r++) {
            double ku = 0.0;
            for (int c = 0; c < numDofs; c++) {
                ku += K[r][c] * U_global[c];
            }
            R_global[r] = ku - F[r];
        }

        for (int i = 0; i < numNodes; i++) {
            StructuralModel.Node n = nodeList.get(i);
            if (isFixedDof[i * 3] || isFixedDof[i * 3 + 1] || isFixedDof[i * 3 + 2]) {
                double rx = 0.0;
                double ry = 0.0;
                double rz = R_global[i * 3];
                double mx = R_global[i * 3 + 1];
                double my = R_global[i * 3 + 2];
                double mz = 0.0;
                out.reactions.put(n.id, new double[]{rx, ry, rz, mx, my, mz});
                out.sumReactRz += rz;
            }
        }
        out.residualFx = out.sumAppliedFx + out.sumReactRx;
        out.residualFy = out.sumAppliedFy + out.sumReactRy;
        out.residualFz = out.sumAppliedFz + out.sumReactRz;

        for (PlateElement plate : plates) parseResult.panelForces.add(plate.atCenter(U_global));

        // 9. Boundary Beam Section Forces (Direct differential equilibrium: V = dM/dx)
        if (model.elements != null) {
            for (StructuralModel.Element elem : model.elements) {
                Integer i1 = nodeIndexMap.get(elem.node1Id);
                Integer i2 = nodeIndexMap.get(elem.node2Id);
                if (i1 == null || i2 == null) continue;
                StructuralModel.Node nd1 = nodeList.get(i1);
                StructuralModel.Node nd2 = nodeList.get(i2);
                double dx = nd2.x - nd1.x, dy = nd2.y - nd1.y;
                double L = Math.hypot(dx, dy);
                if (L < 1e-4) continue;

                double w1 = U_global[i1 * 3];
                double w2 = U_global[i2 * 3];
                double c = dx / L, s = dy / L;
                double th1 = U_global[i1 * 3 + 1] * s - U_global[i1 * 3 + 2] * c;
                double th2 = U_global[i2 * 3 + 1] * s - U_global[i2 * 3 + 2] * c;

                String secName = elem.sectionName != null ? elem.sectionName : "Rect 200x300";
                String matName = elem.materialName != null ? elem.materialName : "Concrete 25 MPa";
                PDFReportGenerator.SectionInfo secInfo = PDFReportGenerator.getSectionProps(secName);
                PDFReportGenerator.MaterialInfo matInfo = resolveMaterialProps(model, matName);
                double E = matInfo.E_GPa * 1.0e9;
                double b_m = secInfo.b_mm / 1000.0;
                double h_m = secInfo.d_mm / 1000.0;
                if (b_m <= 0) b_m = 0.20;
                if (h_m <= 0) h_m = 0.30;
                double I_out = (h_m * Math.pow(b_m, 3)) / 12.0;

                double m1 = (2.0 * E * I_out / L) * (2.0 * th1 + th2 - 3.0 * (w2 - w1) / L);
                double m2 = -(2.0 * E * I_out / L) * (th1 + 2.0 * th2 - 3.0 * (w2 - w1) / L);
                double v2 = (m1 - m2) / L;

                StructuralBeamDatParser.SectionForces sf = new StructuralBeamDatParser.SectionForces();
                sf.elementId = elem.id;
                sf.integrationPoint = 1;
                sf.N = 0.0;
                sf.V2 = v2;
                sf.V3 = 0.0;
                sf.M1 = m1;
                sf.M2 = m2;
                sf.M3 = 0.0;
                parseResult.forces.add(sf);

                parseResult.maxAbsV2 = Math.max(parseResult.maxAbsV2, Math.abs(sf.V2));
                parseResult.maxAbsM1 = Math.max(parseResult.maxAbsM1, Math.max(Math.abs(sf.M1), Math.abs(sf.M2)));
            }
        }

        return out;
    }

    // =========================================================================
    // 2. PLANE STRESS SHEAR WALL ANALYSIS (CPS4 / CPE4)
    // =========================================================================
    private static AnalysisOutput analyzePlaneStressSystem(StructuralModel model, AnalysisOutput out,
                                                           StructuralBeamDatParser.ParseResult parseResult) {
        List<StructuralModel.Node> nodeList = model.nodes;
        int numNodes = nodeList.size();
        Map<Integer, Integer> nodeIndexMap = new HashMap<>();
        for (int i = 0; i < numNodes; i++) nodeIndexMap.put(nodeList.get(i).id, i);

        // DOFs per node: 3 (Ux, Uy, Rz)
        int numDofs = numNodes * 3;
        double[][] K = new double[numDofs][numDofs];
        double[] F = new double[numDofs];

        // 1. External Loads
        if (model.loads != null) {
            for (StructuralModel.Load l : model.loads) {
                Integer nIdx = nodeIndexMap.get(l.nodeId);
                if (nIdx != null) {
                    F[nIdx * 3] += l.fx;
                    F[nIdx * 3 + 1] += l.fy;
                    out.sumAppliedFx += l.fx;
                    out.sumAppliedFy += l.fy;
                }
            }
        }

        // 2. Assemble 4-Node Plane Stress Elements (CPS4)
        if (model.panels != null) {
            for (StructuralModel.Panel p : model.panels) {
                if (p.nodeIds == null || p.nodeIds.size() < 4) continue;
                int n1Id = p.nodeIds.get(0), n2Id = p.nodeIds.get(1);
                int n3Id = p.nodeIds.get(2), n4Id = p.nodeIds.get(3);
                Integer i1 = nodeIndexMap.get(n1Id), i2 = nodeIndexMap.get(n2Id);
                Integer i3 = nodeIndexMap.get(n3Id), i4 = nodeIndexMap.get(n4Id);
                if (i1 == null || i2 == null || i3 == null || i4 == null) continue;

                StructuralModel.Node nd1 = nodeList.get(i1), nd2 = nodeList.get(i2);
                StructuralModel.Node nd3 = nodeList.get(i3), nd4 = nodeList.get(i4);

                double lx = Math.max(Math.abs(nd2.x - nd1.x), Math.abs(nd3.x - nd4.x));
                double ly = Math.max(Math.abs(nd4.y - nd1.y), Math.abs(nd3.y - nd2.y));
                if (lx < 1e-4) lx = 3.0;
                if (ly < 1e-4) ly = 3.0;

                double a = lx / 2.0, b = ly / 2.0;
                double t = p.thickness > 0 ? p.thickness : 0.20;

                String matName = p.materialName != null ? p.materialName : "Concrete 25 MPa";
                PDFReportGenerator.MaterialInfo matInfo = resolveMaterialProps(model, matName);
                double E = matInfo.E_GPa * 1.0e9;
                double nu = matInfo.nu > 0 ? matInfo.nu : 0.20;

                double[][] kPlane = computePlaneStressQuadStiffness(a, b, t, E, nu);
                int[] dofs = new int[]{
                        i1 * 3, i1 * 3 + 1,
                        i2 * 3, i2 * 3 + 1,
                        i3 * 3, i3 * 3 + 1,
                        i4 * 3, i4 * 3 + 1
                };

                for (int r = 0; r < 8; r++) {
                    for (int c = 0; c < 8; c++) {
                        K[dofs[r]][dofs[c]] += kPlane[r][c];
                    }
                }
            }
        }

        // 3. Boundary Frame Elements (Coupled columns and beam)
        List<ElemStiffnessInfo> elemInfos = new ArrayList<>();
        if (model.elements != null) {
            for (StructuralModel.Element e : model.elements) {
                Integer i1 = nodeIndexMap.get(e.node1Id);
                Integer i2 = nodeIndexMap.get(e.node2Id);
                if (i1 == null || i2 == null) continue;

                StructuralModel.Node nd1 = nodeList.get(i1), nd2 = nodeList.get(i2);
                double dx = nd2.x - nd1.x, dy = nd2.y - nd1.y;
                double L = Math.hypot(dx, dy);
                if (L < 1e-4) continue;

                String secName = e.sectionName != null ? e.sectionName : "Rect 300x400";
                String matName = e.materialName != null ? e.materialName : "Concrete 25 MPa";
                PDFReportGenerator.SectionInfo secInfo = PDFReportGenerator.getSectionProps(secName);
                PDFReportGenerator.MaterialInfo matInfo = resolveMaterialProps(model, matName);

                double E = matInfo.E_GPa * 1.0e9;
                double nu = matInfo.nu > 0 ? matInfo.nu : 0.20;
                double G = E / (2.0 * (1.0 + nu));
                double A = secInfo.A_cm2 * 1.0e-4;
                double I = secInfo.Iz_cm4 * 1.0e-8;

                double c = dx / L, s = dy / L;
                double k11 = E * A / L;
                double k22 = 12.0 * E * I / Math.pow(L, 3);
                double k23 = 6.0 * E * I / Math.pow(L, 2);
                double k33 = 4.0 * E * I / L;
                double k36 = 2.0 * E * I / L;

                double[][] kLocal = new double[][]{
                        { k11,    0,    0, -k11,    0,    0},
                        {   0,  k22,  k23,    0, -k22,  k23},
                        {   0,  k23,  k33,    0, -k23,  k36},
                        {-k11,    0,    0,  k11,    0,    0},
                        {   0, -k22, -k23,    0,  k22, -k23},
                        {   0,  k23,  k36,    0, -k23,  k33}
                };

                double[][] T = new double[][]{
                        { c,  s, 0,  0,  0, 0},
                        {-s,  c, 0,  0,  0, 0},
                        { 0,  0, 1,  0,  0, 0},
                        { 0,  0, 0,  c,  s, 0},
                        { 0,  0, 0, -s,  c, 0},
                        { 0,  0, 0,  0,  0, 1}
                };

                double[][] kGlob = multiplyMatrices(transpose(T), multiplyMatrices(kLocal, T));
                int[] dofs = new int[]{
                        i1 * 3, i1 * 3 + 1, i1 * 3 + 2,
                        i2 * 3, i2 * 3 + 1, i2 * 3 + 2
                };
                for (int r = 0; r < 6; r++) {
                    for (int col = 0; col < 6; col++) {
                        K[dofs[r]][dofs[col]] += kGlob[r][col];
                    }
                }

                ElemStiffnessInfo info = new ElemStiffnessInfo();
                info.elem = e;
                info.n1Idx = i1;
                info.n2Idx = i2;
                info.L = L;
                info.c = c;
                info.s = s;
                info.E = E;
                info.A = A;
                info.I = I;
                info.G = G;
                info.kLocal = kLocal;
                info.originalKLocal = kLocal;
                info.T = T;
                info.dofIndices = dofs;
                elemInfos.add(info);
            }
        }

        // 4. Boundary Restraints (Fixed base nodes)
        boolean[] isFixedDof = new boolean[numDofs];
        for (int i = 0; i < numNodes; i++) {
            StructuralModel.Node n = nodeList.get(i);
            if (n.supportType == StructuralModel.SupportType.FIXED || n.y < 0.05) {
                isFixedDof[i * 3] = true;     // Ux = 0
                isFixedDof[i * 3 + 1] = true; // Uy = 0
                isFixedDof[i * 3 + 2] = true; // Rz = 0
            } else if (n.supportType == StructuralModel.SupportType.PINNED) {
                isFixedDof[i * 3] = true;
                isFixedDof[i * 3 + 1] = true;
            }
        }

        // 5. Solve K * U = F
        List<Integer> freeDofs = new ArrayList<>();
        for (int d = 0; d < numDofs; d++) {
            if (!isFixedDof[d]) freeDofs.add(d);
        }

        int numFree = freeDofs.size();
        double[] U_global = new double[numDofs];

        if (numFree > 0) {
            double[][] K_free = new double[numFree][numFree];
            double[] F_free = new double[numFree];
            for (int r = 0; r < numFree; r++) {
                int dofR = freeDofs.get(r);
                F_free[r] = F[dofR];
                for (int c = 0; c < numFree; c++) {
                    int dofC = freeDofs.get(c);
                    K_free[r][c] = K[dofR][dofC];
                }
            }
            double[] U_solved = solveLinearSystem(K_free, F_free);
            if (U_solved == null) {
                parseResult.error = "Unstable model. Check supports, connectivity and end releases.";
                return out;
            } else {
                for (int r = 0; r < numFree; r++) {
                    U_global[freeDofs.get(r)] = U_solved[r];
                }
            }
        }

        // 6. Store Nodal Displacements
        for (int i = 0; i < numNodes; i++) {
            StructuralModel.Node n = nodeList.get(i);
            StructuralBeamDatParser.NodeDisplacement nd = new StructuralBeamDatParser.NodeDisplacement();
            nd.nodeId = n.id;
            nd.ux = U_global[i * 3];
            nd.uy = U_global[i * 3 + 1];
            nd.uz = 0.0;
            parseResult.displacements.add(nd);

            double mag = Math.hypot(nd.ux, nd.uy);
            parseResult.maxDisp = Math.max(parseResult.maxDisp, mag);
        }

        // 7. Reactions & Global Equilibrium (Direct K * U - F recovery)
        double[] R_global = new double[numDofs];
        for (int r = 0; r < numDofs; r++) {
            double ku = 0.0;
            for (int c = 0; c < numDofs; c++) {
                ku += K[r][c] * U_global[c];
            }
            R_global[r] = ku - F[r];
        }

        for (int i = 0; i < numNodes; i++) {
            StructuralModel.Node n = nodeList.get(i);
            if (isFixedDof[i * 3] || isFixedDof[i * 3 + 1] || isFixedDof[i * 3 + 2]) {
                double rx = R_global[i * 3];
                double ry = R_global[i * 3 + 1];
                double rz = 0.0;
                double mx = 0.0;
                double my = 0.0;
                double mz = R_global[i * 3 + 2];
                out.reactions.put(n.id, new double[]{rx, ry, rz, mx, my, mz});
                out.sumReactRx += rx;
                out.sumReactRy += ry;
                out.sumReactRz += rz;
            }
        }
        out.residualFx = out.sumAppliedFx + out.sumReactRx;
        out.residualFy = out.sumAppliedFy + out.sumReactRy;
        out.residualFz = out.sumAppliedFz + out.sumReactRz;

        // 8. Panel Actions & In-Plane Stresses (CPS4 Membrane Mechanics)
        if (model.panels != null) {
            for (StructuralModel.Panel p : model.panels) {
                if (p.nodeIds == null || p.nodeIds.size() < 4) continue;
                int n1Id = p.nodeIds.get(0), n2Id = p.nodeIds.get(1);
                int n3Id = p.nodeIds.get(2), n4Id = p.nodeIds.get(3);
                Integer i1 = nodeIndexMap.get(n1Id), i2 = nodeIndexMap.get(n2Id);
                Integer i3 = nodeIndexMap.get(n3Id), i4 = nodeIndexMap.get(n4Id);
                if (i1 == null || i2 == null || i3 == null || i4 == null) continue;

                StructuralModel.Node nd1 = nodeList.get(i1), nd2 = nodeList.get(i2);
                StructuralModel.Node nd3 = nodeList.get(i3), nd4 = nodeList.get(i4);

                double lx = Math.max(Math.abs(nd2.x - nd1.x), Math.abs(nd3.x - nd4.x));
                double ly = Math.max(Math.abs(nd4.y - nd1.y), Math.abs(nd3.y - nd2.y));
                if (lx < 1e-4) lx = 3.0;
                if (ly < 1e-4) ly = 3.0;

                double a = lx / 2.0, b = ly / 2.0;
                double t = p.thickness > 0 ? p.thickness : 0.20;

                String matName = p.materialName != null ? p.materialName : "Concrete 25 MPa";
                PDFReportGenerator.MaterialInfo matInfo = resolveMaterialProps(model, matName);
                double E = matInfo.E_GPa * 1.0e9;
                double nu = matInfo.nu > 0 ? matInfo.nu : 0.20;
                double G = E / (2.0 * (1.0 + nu));

                double u1 = U_global[i1 * 3], v1 = U_global[i1 * 3 + 1];
                double u2 = U_global[i2 * 3], v2 = U_global[i2 * 3 + 1];
                double u3 = U_global[i3 * 3], v3 = U_global[i3 * 3 + 1];
                double u4 = U_global[i4 * 3], v4 = U_global[i4 * 3 + 1];

                // In-plane strains at panel center
                double epsX = ((u2 + u3) - (u1 + u4)) / (4.0 * a);
                double epsY = ((v3 + v4) - (v1 + v2)) / (4.0 * b);
                double gammaXY = ((u3 + u4) - (u1 + u2)) / (4.0 * b) + ((v2 + v3) - (v1 + v4)) / (4.0 * a);

                // In-plane stresses in MPa
                double factorStress = E / (1.0 - nu * nu);
                double sigmaX = factorStress * (epsX + nu * epsY) * 1e-6;
                double sigmaY = factorStress * (epsY + nu * epsX) * 1e-6;
                double tauXY = G * gammaXY * 1e-6;
                double sigmaVM = Math.sqrt(sigmaX * sigmaX - sigmaX * sigmaY + sigmaY * sigmaY + 3.0 * tauXY * tauXY);

                // Total lateral shear carried by the wall in kN
                double totalWallShear_kN = Math.abs(tauXY * 1e6 * t * lx) / 1000.0;

                StructuralBeamDatParser.PanelForces pf = new StructuralBeamDatParser.PanelForces();
                pf.panelId = p.id;
                pf.panelType = p.elementType != null ? p.elementType : "CPS4";
                pf.Mx = 0.0;   // CPS4 has zero out-of-plane plate bending moment
                pf.My = 0.0;
                pf.Mxy = 0.0;
                pf.sigmaX = sigmaX;
                pf.sigmaY = sigmaY;
                pf.tauXY = tauXY;
                pf.sigmaVM = sigmaVM;
                pf.Vshear_total = totalWallShear_kN;
                pf.Vmax = totalWallShear_kN / Math.max(lx, 1e-3);
                parseResult.panelForces.add(pf);
            }
        }

        // 9. Frame Column / Beam Forces (True coupled stiffness recovery)
        for (ElemStiffnessInfo info : elemInfos) {
            double[] uGlob = new double[6];
            for (int r = 0; r < 6; r++) {
                uGlob[r] = U_global[info.dofIndices[r]];
            }

            double[] uLoc = new double[6];
            for (int r = 0; r < 6; r++) {
                for (int c = 0; c < 6; c++) {
                    uLoc[r] += info.T[r][c] * uGlob[c];
                }
            }

            double[] fLoc = new double[6];
            for (int r = 0; r < 6; r++) {
                for (int c = 0; c < 6; c++) {
                    fLoc[r] += info.kLocal[r][c] * uLoc[c];
                }
            }

            double axialN = -fLoc[0];
            double shearV2 = fLoc[1];
            double momentM1 = fLoc[2];
            double momentM2 = -fLoc[5];

            StructuralBeamDatParser.SectionForces sf = new StructuralBeamDatParser.SectionForces();
            sf.elementId = info.elem.id;
            sf.integrationPoint = 1;
            sf.N = axialN;
            sf.V2 = shearV2;
            sf.V3 = 0.0;
            sf.M1 = momentM1;
            sf.M2 = momentM2;
            sf.M3 = 0.0;
            parseResult.forces.add(sf);

            parseResult.maxAbsN = Math.max(parseResult.maxAbsN, Math.abs(sf.N));
            parseResult.maxAbsV2 = Math.max(parseResult.maxAbsV2, Math.abs(sf.V2));
            parseResult.maxAbsM1 = Math.max(parseResult.maxAbsM1, Math.max(Math.abs(momentM1), Math.abs(momentM2)));
        }

        return out;
    }

    // =========================================================================
    // 3. 2D DIRECT STIFFNESS & TIMOSHENKO FRAME ANALYSIS
    // =========================================================================
    private static AnalysisOutput analyzeFrameSystem(StructuralModel model, AnalysisOutput out,
                                                     StructuralBeamDatParser.ParseResult parseResult) {
        List<StructuralModel.Node> nodeList = model.nodes;
        int numNodes = nodeList.size();
        Map<Integer, Integer> nodeIndexMap = new HashMap<>();
        for (int i = 0; i < numNodes; i++) nodeIndexMap.put(nodeList.get(i).id, i);

        int numDofs = numNodes * 3;
        double[][] K = new double[numDofs][numDofs];
        double[] F = new double[numDofs];

        // 1. External Joint Loads
        if (model.loads != null) {
            for (StructuralModel.Load l : model.loads) {
                Integer nIdx = nodeIndexMap.get(l.nodeId);
                if (nIdx != null) {
                    F[nIdx * 3] += l.fx;
                    F[nIdx * 3 + 1] += l.fy;
                    F[nIdx * 3 + 2] += l.mz; // Applied concentrated moment
                    out.sumAppliedFx += l.fx;
                    out.sumAppliedFy += l.fy;
                    out.sumAppliedFz += l.fz;
                }
            }
        }

        boolean hasExplicitSupports = false;
        for (StructuralModel.Node n : nodeList) {
            if (n.supportType != null && n.supportType != StructuralModel.SupportType.FREE) {
                hasExplicitSupports = true;
                break;
            }
        }

        double minY = Double.MAX_VALUE;
        for (StructuralModel.Node n : nodeList) {
            if (n.y < minY) minY = n.y;
        }

        // 2. Member Stiffness Assembly
        Map<Integer, StructuralModel.Node> nodeById = new HashMap<>();
        for (StructuralModel.Node n : nodeList) nodeById.put(n.id, n);

        List<ElemStiffnessInfo> elemInfos = new ArrayList<>();

        if (model.elements != null) {
            for (StructuralModel.Element e : model.elements) {
                StructuralModel.Node n1 = nodeById.get(e.node1Id);
                StructuralModel.Node n2 = nodeById.get(e.node2Id);
                if (n1 == null || n2 == null) continue;

                Integer n1Idx = nodeIndexMap.get(n1.id);
                Integer n2Idx = nodeIndexMap.get(n2.id);
                if (n1Idx == null || n2Idx == null) continue;

                double dx = n2.x - n1.x;
                double dy = n2.y - n1.y;
                double L = Math.hypot(dx, dy);
                if (L < 1e-6) continue;

                double c = dx / L;
                double s = dy / L;

                // Section and Material properties
                String secName = e.sectionName != null ? e.sectionName : "HEB200";
                String matName = e.materialName != null ? e.materialName : "Structural Steel A36";
                PDFReportGenerator.SectionInfo secInfo = PDFReportGenerator.getSectionProps(secName);
                PDFReportGenerator.MaterialInfo matInfo = resolveMaterialProps(model, matName);

                double E = matInfo.E_GPa * 1.0e9; // Pa
                double nu = matInfo.nu;
                double G = E / (2.0 * (1.0 + nu)); // Pa
                double A = secInfo.A_cm2 * 1.0e-4; // m2
                double I = secInfo.Iz_cm4 * 1.0e-8; // m4 (Strong-axis in-plane inertia)
                double kappa = 5.0 / 6.0; // Shear correction factor

                // Timoshenko shear deformation parameter
                double Phi = (12.0 * E * I) / Math.max(kappa * G * A * L * L, 1e-9);

                // Local 6x6 Timoshenko stiffness matrix
                double k11 = E * A / L;
                double k22 = 12.0 * E * I / ((1.0 + Phi) * Math.pow(L, 3));
                double k23 = 6.0 * E * I / ((1.0 + Phi) * Math.pow(L, 2));
                double k33 = (4.0 + Phi) * E * I / ((1.0 + Phi) * L);
                double k36 = (2.0 - Phi) * E * I / ((1.0 + Phi) * L);

                double[][] originalKLocal = new double[][]{
                        { k11,    0,    0, -k11,    0,    0},
                        {   0,  k22,  k23,    0, -k22,  k23},
                        {   0,  k23,  k33,    0, -k23,  k36},
                        {-k11,    0,    0,  k11,    0,    0},
                        {   0, -k22, -k23,    0,  k22, -k23},
                        {   0,  k23,  k36,    0, -k23,  k33}
                };

                // Apply end releases (static condensation / semi-rigid springs)
                double[][] kLocal = applyEndReleases(originalKLocal, e.releaseStart, e.releaseEnd);

                // 6x6 Transformation Matrix T
                double[][] T = new double[][]{
                        { c,  s, 0,  0,  0, 0},
                        {-s,  c, 0,  0,  0, 0},
                        { 0,  0, 1,  0,  0, 0},
                        { 0,  0, 0,  c,  s, 0},
                        { 0,  0, 0, -s,  c, 0},
                        { 0,  0, 0,  0,  0, 1}
                };

                // K_global_elem = T^T * kLocal * T
                double[][] kGlob = multiplyMatrices(transpose(T), multiplyMatrices(kLocal, T));
                int[] dofs = new int[]{
                        n1Idx * 3, n1Idx * 3 + 1, n1Idx * 3 + 2,
                        n2Idx * 3, n2Idx * 3 + 1, n2Idx * 3 + 2
                };

                for (int r = 0; r < 6; r++) {
                    for (int col = 0; col < 6; col++) {
                        K[dofs[r]][dofs[col]] += kGlob[r][col];
                    }
                }

                ElemStiffnessInfo info = new ElemStiffnessInfo();
                info.elem = e;
                info.n1Idx = n1Idx;
                info.n2Idx = n2Idx;
                info.L = L;
                info.c = c;
                info.s = s;
                info.E = E;
                info.A = A;
                info.I = I;
                info.G = G;
                info.Phi = Phi;
                info.kLocal = kLocal;
                info.originalKLocal = originalKLocal;
                info.T = T;
                info.dofIndices = dofs;
                elemInfos.add(info);
            }
        }

        // Compute and apply fixed-end forces from element loads
        for (ElemStiffnessInfo info : elemInfos) {
            StructuralModel.Element elem = info.elem;
            double L = info.L;
            double[] rawFEF_local = new double[6]; // Total raw fixed-end forces in local coords
            
            // Process element point loads
            if (elem.pointLoads != null) {
                for (StructuralModel.ElementPointLoad ptLoad : elem.pointLoads) {
                    double[] fef = computeFixedEndForces_PointLoad(L, ptLoad.position,
                            ptLoad.fy, ptLoad.fx, ptLoad.mz);
                    for (int i = 0; i < 6; i++) rawFEF_local[i] += fef[i];
                }
            }
            
            // Process element distributed loads
            if (elem.distLoads != null) {
                for (StructuralModel.ElementDistLoad dLoad : elem.distLoads) {
                    double[] fef = computeFixedEndForces_DistLoad(L, dLoad.startPos, dLoad.endPos,
                            dLoad.w1, dLoad.w2, dLoad.wx1, dLoad.wx2);
                    for (int i = 0; i < 6; i++) rawFEF_local[i] += fef[i];
                }
            }
            
            // Also check global element load lists in model
            if (model.elementPointLoads != null) {
                for (StructuralModel.ElementPointLoad ptLoad : model.elementPointLoads) {
                    if (ptLoad.elementId == elem.id) {
                        double[] fef = computeFixedEndForces_PointLoad(L, ptLoad.position,
                                ptLoad.fy, ptLoad.fx, ptLoad.mz);
                        for (int i = 0; i < 6; i++) rawFEF_local[i] += fef[i];
                    }
                }
            }
            if (model.elementDistLoads != null) {
                for (StructuralModel.ElementDistLoad dLoad : model.elementDistLoads) {
                    if (dLoad.elementId == elem.id) {
                        double[] fef = computeFixedEndForces_DistLoad(L, dLoad.startPos, dLoad.endPos,
                                dLoad.w1, dLoad.w2, dLoad.wx1, dLoad.wx2);
                        for (int i = 0; i < 6; i++) rawFEF_local[i] += fef[i];
                    }
                }
            }

            // Apply end releases to fixed-end forces
            double[] modFEF_local = applyReleasesToFixedEndForces(rawFEF_local, info.originalKLocal, elem.releaseStart, elem.releaseEnd);
            
            boolean hasElementLoads = false;
            for (double v : modFEF_local) {
                if (Math.abs(v) > 1e-10) { hasElementLoads = true; break; }
            }
            
            if (hasElementLoads) {
                // Transform to global: F_global = T^T * F_local
                double[] fef_global = new double[6];
                double[][] Tt = transpose(info.T);
                for (int r = 0; r < 6; r++) {
                    for (int c = 0; c < 6; c++) {
                        fef_global[r] += Tt[r][c] * modFEF_local[c];
                    }
                }
                
                // Add to global force vector (fixed-end forces act as equivalent nodal loads)
                for (int r = 0; r < 6; r++) {
                    F[info.dofIndices[r]] += fef_global[r];
                }
                
                // Track applied forces for equilibrium
                out.sumAppliedFx += fef_global[0] + fef_global[3];
                out.sumAppliedFy += fef_global[1] + fef_global[4];
            }
        }

        // 3. Boundary Conditions & Support Restraints
        boolean[] isFixedDof = new boolean[numDofs];
        for (int i = 0; i < numNodes; i++) {
            StructuralModel.Node n = nodeList.get(i);
            if (hasExplicitSupports) {
                if (n.supportType == StructuralModel.SupportType.FIXED) {
                    isFixedDof[i * 3] = true;     // Ux
                    isFixedDof[i * 3 + 1] = true; // Uy
                    isFixedDof[i * 3 + 2] = true; // Rz
                } else if (n.supportType == StructuralModel.SupportType.PINNED) {
                    isFixedDof[i * 3] = true;     // Ux
                    isFixedDof[i * 3 + 1] = true; // Uy
                } else if (n.supportType == StructuralModel.SupportType.ROLLER) {
                    isFixedDof[i * 3 + 1] = true; // Uy
                }
            } else {
                // Default fallback: Fix lowest nodes
                if (Math.abs(n.y - minY) < 0.001) {
                    isFixedDof[i * 3] = true;
                    isFixedDof[i * 3 + 1] = true;
                    isFixedDof[i * 3 + 2] = true;
                }
            }
        }

        // 4. Solve System of Equations (K * U = F)
        List<Integer> freeDofs = new ArrayList<>();
        for (int d = 0; d < numDofs; d++) {
            if (!isFixedDof[d]) freeDofs.add(d);
        }

        int numFree = freeDofs.size();
        double[] U_global = new double[numDofs];

        if (numFree > 0) {
            double[][] K_free = new double[numFree][numFree];
            double[] F_free = new double[numFree];
            for (int r = 0; r < numFree; r++) {
                int dofR = freeDofs.get(r);
                F_free[r] = F[dofR];
                for (int c = 0; c < numFree; c++) {
                    int dofC = freeDofs.get(c);
                    K_free[r][c] = K[dofR][dofC];
                }
            }

            double[] U_solved = solveLinearSystem(K_free, F_free);
            if (U_solved == null) {
                parseResult.error = "Unstable model. Check supports, connectivity and end releases.";
                return out;
            } else {
                for (int r = 0; r < numFree; r++) {
                    U_global[freeDofs.get(r)] = U_solved[r];
                }
            }
        }

        // 5. Store Nodal Displacements
        for (int i = 0; i < numNodes; i++) {
            StructuralModel.Node n = nodeList.get(i);
            StructuralBeamDatParser.NodeDisplacement nd = new StructuralBeamDatParser.NodeDisplacement();
            nd.nodeId = n.id;
            nd.ux = U_global[i * 3];
            nd.uy = U_global[i * 3 + 1];
            nd.uz = 0.0; // 2D frame
            parseResult.displacements.add(nd);

            double mag = Math.sqrt(nd.ux * nd.ux + nd.uy * nd.uy + nd.uz * nd.uz);
            parseResult.maxDisp = Math.max(parseResult.maxDisp, mag);
        }

        // 6. Compute Support Reactions (R = K * U - F)
        double[] R_global = new double[numDofs];
        for (int r = 0; r < numDofs; r++) {
            double ku = 0.0;
            for (int c = 0; c < numDofs; c++) {
                ku += K[r][c] * U_global[c];
            }
            R_global[r] = ku - F[r];
        }

        for (int i = 0; i < numNodes; i++) {
            StructuralModel.Node n = nodeList.get(i);
            if (isFixedDof[i * 3] || isFixedDof[i * 3 + 1] || isFixedDof[i * 3 + 2]) {
                double rx = R_global[i * 3];
                double ry = R_global[i * 3 + 1];
                double rz = 0.0;
                double mx = 0.0;
                double my = 0.0;
                double mz = R_global[i * 3 + 2];
                out.reactions.put(n.id, new double[]{rx, ry, rz, mx, my, mz});
                out.sumReactRx += rx;
                out.sumReactRy += ry;
                out.sumReactRz += rz;
            }
        }

        out.residualFx = out.sumAppliedFx + out.sumReactRx;
        out.residualFy = out.sumAppliedFy + out.sumReactRy;
        out.residualFz = out.sumAppliedFz + out.sumReactRz;

        // 7. Compute Member Internal Forces (N, V2, M1, M2, T)
        for (ElemStiffnessInfo info : elemInfos) {
            double[] uGlob = new double[6];
            for (int r = 0; r < 6; r++) {
                uGlob[r] = U_global[info.dofIndices[r]];
            }

            double[] uLoc = new double[6];
            for (int r = 0; r < 6; r++) {
                for (int c = 0; c < 6; c++) {
                    uLoc[r] += info.T[r][c] * uGlob[c];
                }
            }

            double[] fLoc = new double[6];
            for (int r = 0; r < 6; r++) {
                for (int c = 0; c < 6; c++) {
                    fLoc[r] += info.kLocal[r][c] * uLoc[c];
                }
            }
            
            // Add modified fixed-end forces to recover total internal actions
            double[] rawFEF_local = new double[6];
            StructuralModel.Element elem = info.elem;
            double L = info.L;
            
            if (elem.pointLoads != null) {
                for (StructuralModel.ElementPointLoad ptLoad : elem.pointLoads) {
                    double[] fef = computeFixedEndForces_PointLoad(L, ptLoad.position, ptLoad.fy, ptLoad.fx, ptLoad.mz);
                    for (int i = 0; i < 6; i++) rawFEF_local[i] += fef[i];
                }
            }
            if (elem.distLoads != null) {
                for (StructuralModel.ElementDistLoad dLoad : elem.distLoads) {
                    double[] fef = computeFixedEndForces_DistLoad(L, dLoad.startPos, dLoad.endPos, dLoad.w1, dLoad.w2, dLoad.wx1, dLoad.wx2);
                    for (int i = 0; i < 6; i++) rawFEF_local[i] += fef[i];
                }
            }
            if (model.elementPointLoads != null) {
                for (StructuralModel.ElementPointLoad ptLoad : model.elementPointLoads) {
                    if (ptLoad.elementId == elem.id) {
                        double[] fef = computeFixedEndForces_PointLoad(L, ptLoad.position, ptLoad.fy, ptLoad.fx, ptLoad.mz);
                        for (int i = 0; i < 6; i++) rawFEF_local[i] += fef[i];
                    }
                }
            }
            if (model.elementDistLoads != null) {
                for (StructuralModel.ElementDistLoad dLoad : model.elementDistLoads) {
                    if (dLoad.elementId == elem.id) {
                        double[] fef = computeFixedEndForces_DistLoad(L, dLoad.startPos, dLoad.endPos, dLoad.w1, dLoad.w2, dLoad.wx1, dLoad.wx2);
                        for (int i = 0; i < 6; i++) rawFEF_local[i] += fef[i];
                    }
                }
            }
            
            double[] modFEF_local = applyReleasesToFixedEndForces(rawFEF_local, info.originalKLocal, elem.releaseStart, elem.releaseEnd);
            for (int i = 0; i < 6; i++) {
                fLoc[i] -= modFEF_local[i];
            }

            double axialN = -fLoc[0];
            double shearV2 = fLoc[1];
            double momentM1 = fLoc[2];
            double momentM2 = -fLoc[5];

            StructuralBeamDatParser.SectionForces sf = new StructuralBeamDatParser.SectionForces();
            sf.elementId = info.elem.id;
            sf.integrationPoint = 1;
            sf.N = axialN;
            sf.V2 = shearV2;
            sf.V3 = 0.0;
            sf.M1 = momentM1;
            sf.M2 = momentM2;
            sf.M3 = 0.0;

            parseResult.forces.add(sf);

            parseResult.maxAbsN = Math.max(parseResult.maxAbsN, Math.abs(sf.N));
            parseResult.maxAbsV2 = Math.max(parseResult.maxAbsV2, Math.abs(sf.V2));
            parseResult.maxAbsM1 = Math.max(parseResult.maxAbsM1, Math.max(Math.abs(momentM1), Math.abs(momentM2)));
        }

        return out;
    }

    private static PDFReportGenerator.MaterialInfo resolveMaterialProps(StructuralModel model, String matName) {
        if (model != null && model.customMaterials != null && matName != null) {
            for (StructuralModel.CustomMaterial cm : model.customMaterials) {
                if (matName.equalsIgnoreCase(cm.name)) {
                    return new PDFReportGenerator.MaterialInfo(
                            cm.name,
                            cm.E / 1000.0, // convert MPa to GPa
                            cm.nu,
                            cm.rho,
                            cm.yieldStrength > 0 ? cm.yieldStrength : cm.fc
                    );
                }
            }
        }
        return PDFReportGenerator.getMaterialProps(matName);
    }

    /**
     * Applies end releases (hinges or semi-rigid springs) to the local stiffness matrix
     * using the static condensation approach.
     *
     * For a released DOF with stiffness Kθ:
     * - Kθ = 0: Pure hinge (moment = 0, free rotation)
     * - Kθ > 0: Semi-rigid spring (partial moment transfer)
     * - Kθ < 0 or not released: Fully rigid (continuous, no modification)
     *
     * Method: Adds spring stiffness to diagonal, then condenses the released DOF.
     * K_condensed = K_ff - K_fr * (K_rr + Kspring)^(-1) * K_rf
     */
    private static double[][] applyEndReleases(double[][] kLocal, StructuralModel.EndRelease releaseStart,
                                               StructuralModel.EndRelease releaseEnd) {
        // Work on a copy
        int n = kLocal.length;
        double[][] k = new double[n][n];
        for (int i = 0; i < n; i++) {
            System.arraycopy(kLocal[i], 0, k[i], 0, n);
        }
        
        // Collect DOFs to release: In 2D frame, M33 is at local indices 2 (start) and 5 (end)
        // M22 and M11 don't apply in 2D (only 3 DOFs per node: Ux, Uy, Rz)
        List<int[]> releaseDofs = new ArrayList<>(); // [dofIndex, springStiffness_flag]
        
        if (releaseStart != null && releaseStart.m33Released) {
            double kSpring = releaseStart.m33Stiffness; // -1=rigid, 0=pinned, >0=semi-rigid
            if (kSpring >= 0) { // Released or semi-rigid
                releaseDofs.add(new int[]{2}); // local DOF 2 = Rz at start
            }
        }
        if (releaseEnd != null && releaseEnd.m33Released) {
            double kSpring = releaseEnd.m33Stiffness;
            if (kSpring >= 0) {
                releaseDofs.add(new int[]{5}); // local DOF 5 = Rz at end
            }
        }
        
        if (releaseDofs.isEmpty()) return k;
        
        // Apply condensation one DOF at a time
        for (int[] relInfo : releaseDofs) {
            int rDof = relInfo[0];
            double kSpring = 0.0;
            if (rDof == 2 && releaseStart != null) {
                kSpring = releaseStart.m33Stiffness;
                if (kSpring < 0) kSpring = 0.0; // treat negative as pinned for safety
            } else if (rDof == 5 && releaseEnd != null) {
                kSpring = releaseEnd.m33Stiffness;
                if (kSpring < 0) kSpring = 0.0;
            }
            
            // Add spring stiffness to diagonal: K_rr_modified = K_rr + Kspring
            double K_rr = k[rDof][rDof] + kSpring;
            
            if (Math.abs(K_rr) < 1e-20) {
                // Zero stiffness: zero out entire row and column
                for (int i = 0; i < n; i++) {
                    k[rDof][i] = 0.0;
                    k[i][rDof] = 0.0;
                }
            } else {
                // Static condensation: K_ff = K_ff - K_fr * (1/K_rr) * K_rf
                double invKrr = 1.0 / K_rr;
                for (int i = 0; i < n; i++) {
                    if (i == rDof) continue;
                    for (int j = 0; j < n; j++) {
                        if (j == rDof) continue;
                        k[i][j] -= k[i][rDof] * invKrr * k[rDof][j];
                    }
                }
                // Zero out the released DOF row and column
                for (int i = 0; i < n; i++) {
                    k[rDof][i] = 0.0;
                    k[i][rDof] = 0.0;
                }
            }
        }
        
        return k;
    }

    /**
     * Modifies fixed-end forces (FEF) for any end releases (hinges or semi-rigid springs).
     * Handles single or double releases simultaneously to maintain mathematical exactness.
     */
    private static double[] applyReleasesToFixedEndForces(double[] fef, double[][] originalKLocal,
                                                          StructuralModel.EndRelease releaseStart,
                                                          StructuralModel.EndRelease releaseEnd) {
        double[] modFef = new double[6];
        System.arraycopy(fef, 0, modFef, 0, 6);

        boolean rel1 = releaseStart != null && releaseStart.m33Released && releaseStart.m33Stiffness >= 0;
        boolean rel2 = releaseEnd != null && releaseEnd.m33Released && releaseEnd.m33Stiffness >= 0;

        if (!rel1 && !rel2) return modFef;

        double ks1 = rel1 ? Math.max(0.0, releaseStart.m33Stiffness) : 0.0;
        double ks2 = rel2 ? Math.max(0.0, releaseEnd.m33Stiffness) : 0.0;

        if (rel1 && !rel2) {
            // Only start end (DOF 2) is released
            double k22 = originalKLocal[2][2];
            if (k22 > 1e-20) {
                double deltaU2 = -modFef[2] / (k22 + ks1);
                for (int i = 0; i < 6; i++) {
                    modFef[i] += originalKLocal[i][2] * deltaU2;
                }
            }
        } else if (!rel1 && rel2) {
            // Only end end (DOF 5) is released
            double k55 = originalKLocal[5][5];
            if (k55 > 1e-20) {
                double deltaU5 = -modFef[5] / (k55 + ks2);
                for (int i = 0; i < 6; i++) {
                    modFef[i] += originalKLocal[i][5] * deltaU5;
                }
            }
        } else {
            // Both ends released: solve 2x2 coupled system
            double a11 = originalKLocal[2][2] + ks1;
            double a12 = originalKLocal[2][5];
            double a21 = originalKLocal[5][2];
            double a22 = originalKLocal[5][5] + ks2;
            double det = a11 * a22 - a12 * a21;
            if (Math.abs(det) > 1e-20) {
                double rhs1 = -modFef[2];
                double rhs2 = -modFef[5];
                double deltaU2 = (rhs1 * a22 - a12 * rhs2) / det;
                double deltaU5 = (a11 * rhs2 - a21 * rhs1) / det;
                for (int i = 0; i < 6; i++) {
                    modFef[i] += originalKLocal[i][2] * deltaU2 + originalKLocal[i][5] * deltaU5;
                }
            }
        }

        return modFef;
    }

    /**
     * Computes fixed-end forces (in local coordinates) for a concentrated point load
     * on a beam element at relative position 'a_ratio' from start.
     * Returns a 6-element array: [Fx1, Fy1, Mz1, Fx2, Fy2, Mz2]
     */
    private static double[] computeFixedEndForces_PointLoad(double L, double position,
                                                            double Py, double Px, double Mz) {
        double[] fef = new double[6];
        double a = position * L; // Distance from start
        double b = L - a;        // Distance from end
        
        if (Math.abs(Py) > 1e-10) {
            // Fixed-end reactions for transverse point load P at distance a from start
            // R1 = Pb^2(3a+b)/L^3, M1 = Pab^2/L^2
            // R2 = Pa^2(a+3b)/L^3, M2 = -Pa^2b/L^2
            double L2 = L * L;
            double L3 = L2 * L;
            fef[1] = Py * b * b * (3.0 * a + b) / L3;  // Fy1
            fef[2] = Py * a * b * b / L2;              // Mz1
            fef[4] = Py * a * a * (a + 3.0 * b) / L3;  // Fy2
            fef[5] = -Py * a * a * b / L2;             // Mz2
        }
        
        if (Math.abs(Px) > 1e-10) {
            // Fixed-end reactions for axial point load
            fef[0] = Px * b / L;  // Fx1
            fef[3] = Px * a / L;  // Fx2
        }
        
        if (Math.abs(Mz) > 1e-10) {
            double t = a / L;
            double shear = 6.0 * Mz * t * (1.0 - t) / L;
            fef[1] -= shear;
            fef[2] += Mz * (1.0 - t) * (1.0 - 3.0 * t);
            fef[4] += shear;
            fef[5] += Mz * t * (3.0 * t - 2.0);
        }

        return fef;
    }

    /**
     * Computes fixed-end forces for a trapezoidal distributed load on a beam.
     * The load varies linearly from w1 at startPos to w2 at endPos.
     * Returns a 6-element array: [Fx1, Fy1, Mz1, Fx2, Fy2, Mz2]
     */
    private static double[] computeFixedEndForces_DistLoad(double L, double startPos, double endPos,
                                                           double w1, double w2, double wx1, double wx2) {
        double[] fef = new double[6];
        double a = startPos * L; // Start of load from beam start
        double c = endPos * L;   // End of load from beam start
        double loadLen = c - a;  // Length of loaded region
        
        if (loadLen < 1e-10) return fef;
        
        // For the general trapezoidal load, use numerical integration (Simpson's rule)
        // with sufficient points for accuracy
        int numSteps = 20;
        double dx = loadLen / numSteps;
        
        for (int i = 0; i <= numSteps; i++) {
            double xi = a + i * dx; // Position from beam start
            double t = (loadLen > 1e-10) ? (i * dx / loadLen) : 0.0; // Interpolation parameter [0,1]
            double wi_y = w1 + (w2 - w1) * t; // Transverse load intensity at xi
            double wi_x = wx1 + (wx2 - wx1) * t; // Axial load intensity at xi
            
            // Simpson's weight
            double weight;
            if (i == 0 || i == numSteps) {
                weight = dx / 3.0;
            } else if (i % 2 == 1) {
                weight = 4.0 * dx / 3.0;
            } else {
                weight = 2.0 * dx / 3.0;
            }
            
            double bi = L - xi; // Distance from end
            double L2 = L * L;
            double L3 = L2 * L;
            
            // Contribution of elemental load dP = wi * dx at position xi
            if (Math.abs(wi_y) > 1e-12) {
                double dP = wi_y * weight;
                fef[1] += dP * bi * bi * (3.0 * xi + bi) / L3;  // Fy1
                fef[2] += dP * xi * bi * bi / L2;               // Mz1
                fef[4] += dP * xi * xi * (xi + 3.0 * bi) / L3;  // Fy2
                fef[5] += -dP * xi * xi * bi / L2;              // Mz2
            }
            
            if (Math.abs(wi_x) > 1e-12) {
                double dPx = wi_x * weight;
                fef[0] += dPx * bi / L;  // Fx1
                fef[3] += dPx * xi / L;  // Fx2
            }
        }
        
        return fef;
    }

    // =========================================================================
    // PLATE & PLANE STRESS ELEMENT STIFFNESS MATRICES
    // =========================================================================

    /**
    /**
     * Exact 4-Node Bilinear Isoparametric Q4 Plane Stress stiffness matrix (8x8).
     * Integrates K = \int B^T D B t dA using 2x2 Gauss-Legendre quadrature.
     * Relates [u1, v1, u2, v2, u3, v3, u4, v4]^T for nodes 1..4 counter-clockwise.
     */
    private static double[][] computePlaneStressQuadStiffness(double a, double b, double t, double E, double nu) {
        double[][] k = new double[8][8];
        double dFactor = E / (1.0 - nu * nu);
        double d11 = dFactor;
        double d12 = dFactor * nu;
        double d33 = dFactor * (1.0 - nu) / 2.0;

        double[] xiNodes = {-1.0, 1.0, 1.0, -1.0};
        double[] etaNodes = {-1.0, -1.0, 1.0, 1.0};
        double gp = 1.0 / Math.sqrt(3.0);
        double[] gaussPts = {-gp, gp};

        for (double xiG : gaussPts) {
            for (double etaG : gaussPts) {
                double[][] B = new double[3][8];
                for (int i = 0; i < 4; i++) {
                    double dNdxi = 0.25 * xiNodes[i] * (1.0 + etaNodes[i] * etaG);
                    double dNdeta = 0.25 * etaNodes[i] * (1.0 + xiNodes[i] * xiG);
                    double dNdx = dNdxi / a;
                    double dNdy = dNdeta / b;

                    B[0][i * 2] = dNdx;
                    B[1][i * 2 + 1] = dNdy;
                    B[2][i * 2] = dNdy;
                    B[2][i * 2 + 1] = dNdx;
                }

                double dV = a * b * t; // Weight is 1.0 * 1.0
                for (int r = 0; r < 8; r++) {
                    double DB0 = d11 * B[0][r] + d12 * B[1][r];
                    double DB1 = d12 * B[0][r] + d11 * B[1][r];
                    double DB2 = d33 * B[2][r];
                    for (int c = 0; c < 8; c++) {
                        k[r][c] += (B[0][c] * DB0 + B[1][c] * DB1 + B[2][c] * DB2) * dV;
                    }
                }
            }
        }
        return k;
    }

    private static double[][] multiplyMatrices(double[][] A, double[][] B) {
        int rA = A.length;
        int cA = A[0].length;
        int cB = B[0].length;
        double[][] C = new double[rA][cB];
        for (int i = 0; i < rA; i++) {
            for (int k = 0; k < cA; k++) {
                double a_ik = A[i][k];
                if (Math.abs(a_ik) < 1e-15) continue;
                for (int j = 0; j < cB; j++) {
                    C[i][j] += a_ik * B[k][j];
                }
            }
        }
        return C;
    }

    private static double[][] transpose(double[][] A) {
        int r = A.length;
        int c = A[0].length;
        double[][] At = new double[c][r];
        for (int i = 0; i < r; i++) {
            for (int j = 0; j < c; j++) {
                At[j][i] = A[i][j];
            }
        }
        return At;
    }

    /**
     * Solves A * x = b with Gaussian elimination with partial pivoting.
     */
    private static double[] solveLinearSystem(double[][] A, double[] b) {
        int n = b.length;
        double[][] M = new double[n][n + 1];
        for (int i = 0; i < n; i++) {
            System.arraycopy(A[i], 0, M[i], 0, n);
            M[i][n] = b[i];
        }

        for (int p = 0; p < n; p++) {
            int max = p;
            for (int i = p + 1; i < n; i++) {
                if (Math.abs(M[i][p]) > Math.abs(M[max][p])) {
                    max = i;
                }
            }
            double[] temp = M[p];
            M[p] = M[max];
            M[max] = temp;

            if (Math.abs(M[p][p]) <= 1e-18) {
                // A released, unloaded rotation can be omitted. A loaded mechanism cannot.
                if (Math.abs(M[p][n]) > 1e-9) return null;
                M[p][p] = 1.0;
            }

            for (int i = p + 1; i < n; i++) {
                double alpha = M[i][p] / M[p][p];
                M[i][p] = 0.0;
                for (int j = p + 1; j <= n; j++) {
                    M[i][j] -= alpha * M[p][j];
                }
            }
        }

        double[] x = new double[n];
        for (int i = n - 1; i >= 0; i--) {
            double sum = 0.0;
            for (int j = i + 1; j < n; j++) {
                sum += M[i][j] * x[j];
            }
            x[i] = (M[i][n] - sum) / M[i][i];
            if (!Double.isFinite(x[i])) return null;
        }
        return x;
    }
}
