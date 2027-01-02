package com.diamon.civil.structural.engine;

import java.util.Arrays;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.Test;
import static org.junit.Assert.*;

public class ResultIntegrityTest {
    @Test public void plateRigidMotionAndCurvaturePatch() {
        StructuralModel.Node[] corners = {
                new StructuralModel.Node(1,0,0,0), new StructuralModel.Node(2,4,0,0),
                new StructuralModel.Node(3,4,2,0), new StructuralModel.Node(4,0,2,0)};
        StructuralModel.Panel p = new StructuralModel.Panel(1, Arrays.asList(1,2,3,4), 0.12,"steel","S4R");
        PlateElement plate = new PlateElement(p, corners, new int[]{0,1,2,3,4,5,6,7,8,9,10,11},
                0.12, 200e9, 0.25);
        double[][] stiffness = new double[12][12];
        plate.assemble(stiffness);
        double[] rigid = new double[12], bending = new double[12];
        for (int i = 0; i < 4; i++) {
            double x = corners[i].x, y = corners[i].y;
            rigid[3*i] = 0.03 + 0.01*y - 0.04*x;
            rigid[3*i+1] = 0.01;
            rigid[3*i+2] = 0.04;
            bending[3*i] = -0.001*x*x/2;
            bending[3*i+2] = 0.001*x;
        }
        for (double[] row : stiffness) {
            double action = 0;
            for (int j = 0; j < 12; j++) action += row[j]*rigid[j];
            assertEquals(0, action, 1e-5);
        }
        StructuralBeamDatParser.PanelForces m = plate.atCenter(bending);
        double d = 200e9 * Math.pow(0.12,3) / (12 * (1 - 0.25*0.25));
        assertEquals(d*0.001/1000, m.Mx, 1e-9);
        assertEquals(m.Mx*0.25, m.My, 1e-9);
        assertEquals(0, m.Vmax, 1e-9);
    }

    @Test public void spanCoupleIsNotLostOrReversed() {
        StructuralModel model = new StructuralModel();
        model.nodes.add(new StructuralModel.Node(1,0,0,0,StructuralModel.SupportType.FIXED));
        model.nodes.add(new StructuralModel.Node(2,2,0,0));
        model.elements.add(new StructuralModel.Element(1,1,2,"Rect 100x100","Steel"));
        model.elementPointLoads.add(new StructuralModel.ElementPointLoad(1,0.3,0,0,1000));
        assertTrue(FrameAnalysisEngine.needsMemberAnalysis(model));
        FrameAnalysisEngine.AnalysisOutput a = FrameAnalysisEngine.analyze(model);
        assertNull(a.parseResult.error);
        assertEquals(-1000, a.reactions.get(1)[5], 1e-7);
        assertEquals(0, a.reactions.get(1)[1], 1e-7);
        assertTrue(a.parseResult.displacements.get(1).uy > 0);
    }

    @Test public void reportsLastIncrementOnlyAndRejectsNonFiniteValues() throws Exception {
        Path dat = Files.createTempFile("static", ".dat");
        try {
            String header = " displacements (vx,vy,vz) for set NALL and time ";
            Files.writeString(dat, header + "1\n1 0 0.1 0\n\n" + header + "2\n1 0 -1D-3 0\n");
            StructuralBeamDatParser parser = new StructuralBeamDatParser();
            StructuralBeamDatParser.ParseResult r = parser.parse(dat.toFile());
            assertEquals(1, r.displacements.size());
            assertEquals(0.001, r.maxDisp, 1e-12);
            Files.writeString(dat, header + "3\n1 NaN 0 0\n");
            assertNotNull(parser.parse(dat.toFile()).error);
        } finally {
            Files.deleteIfExists(dat);
        }
    }

    @Test public void distributedAndPointLoadsHaveCorrectJumpsAndEndActions() {
        StructuralModel model = new StructuralModel();
        model.nodes.add(new StructuralModel.Node(1,0,0,0,StructuralModel.SupportType.FIXED));
        model.nodes.add(new StructuralModel.Node(2,2,0,0));
        StructuralModel.Element e = new StructuralModel.Element(1,1,2,"Rect 100x100","Steel");
        model.elements.add(e);
        e.distLoads.add(new StructuralModel.ElementDistLoad(1,0.25,0.75,-1000,-3000));
        model.elementPointLoads.add(new StructuralModel.ElementPointLoad(1,0.4,-500,0,200));
        FrameAnalysisEngine.AnalysisOutput a = FrameAnalysisEngine.analyze(model);
        assertTrue(a.forcesBalanced());
        assertEquals(-2500, a.sumAppliedFy, 1e-8);
        assertEquals(2366.66666667, a.reactions.get(1)[5], 1e-6);
        java.util.List<MemberActions.Cut> cuts = MemberActions.stations(model,e,a.parseResult.forces.get(0),2);
        MemberActions.Cut left = cuts.get(2), right = cuts.get(3), end = cuts.get(cuts.size()-1);
        assertEquals(0.8, left.x, 1e-12);
        assertEquals(2110, left.v, 1e-6);
        assertEquals(-500, right.v - left.v, 1e-6);
        assertEquals(200, right.m - left.m, 1e-6);
        assertEquals(0, end.v, 1e-6);
        assertEquals(0, end.m, 1e-6);
    }

    @Test public void interiorMomentExtremumAndUnbalancedForces() {
        StructuralModel model = new StructuralModel();
        StructuralModel.Element e = new StructuralModel.Element(1,1,2,"Rect 100x100","Steel");
        StructuralBeamDatParser.SectionForces sf = new StructuralBeamDatParser.SectionForces();
        sf.V2 = 3000;
        e.distLoads.add(new StructuralModel.ElementDistLoad(1,0,1,-1000,-1000));
        java.util.List<MemberActions.Cut> cuts = MemberActions.stations(model,e,sf,10);
        assertEquals(3, cuts.get(1).x, 1e-12);
        assertEquals(-4500, cuts.get(1).m, 1e-12);
        assertFalse(FrameAnalysisEngine.AnalysisOutput.balanced(1000,-999.95));
        assertFalse(FrameAnalysisEngine.AnalysisOutput.balanced(Double.NaN,0));
        assertTrue(FrameAnalysisEngine.AnalysisOutput.balanced(1000,-1000.000001));
    }

    @Test public void missingSupportsAndMechanismsDoNotBecomeFixedBeams() {
        StructuralModel model = new StructuralModel();
        model.nodes.add(new StructuralModel.Node(1,0,0,0));
        model.nodes.add(new StructuralModel.Node(2,2,0,0));
        model.elements.add(new StructuralModel.Element(1,1,2,"Rect 100x100","Steel"));
        model.loads.add(new StructuralModel.Load(2,0,-1000,0));
        assertNotNull(FrameAnalysisEngine.analyze(model).parseResult.error);
        model.nodes.get(0).supportType = StructuralModel.SupportType.PINNED;
        assertNotNull(FrameAnalysisEngine.analyze(model).parseResult.error);
        model.nodes.get(0).supportType = StructuralModel.SupportType.FIXED;
        model.nodes.get(1).z = 1;
        assertFalse(FrameAnalysisEngine.supportsIndependentCheck(model));
    }

    @Test public void equivalentBeamPreservesBothSectionProperties() {
        double[] rect = BeamSection.rectangleMetres(7810,56960000);
        assertEquals(0.00781, rect[0] * rect[1], 1e-12);
        assertEquals(5696e-8, rect[0] * Math.pow(rect[1],3) / 12, 1e-12);
    }
}
