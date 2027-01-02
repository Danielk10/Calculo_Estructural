package com.diamon.civil.solids.engine;

import com.diamon.civil.solids.export.SolidPDFReportGenerator;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Locale;

import static org.junit.Assert.*;

public class SolidResultsTest {
    @Rule public TemporaryFolder temp = new TemporaryFolder();

    private File write(String suffix, String data) throws IOException {
        File f = new File(temp.getRoot(), "job_solid" + suffix);
        Files.write(f.toPath(), data.getBytes(StandardCharsets.US_ASCII));
        return f;
    }

    @Test public void finalIncrementExcludesReactionsAndKeepsRealZeroNode() throws Exception {
        write(".dat", "displacements (vx,vy,vz) for set NALL and time 1\n1 13 0 0\n" +
                "displacements (vx,vy,vz) for set NALL and time 2\n7 0 0 0\n" +
                "forces (fx,fy,fz) for set FIX and time 2\n1 900 400 200\n" +
                "stresses (elem, integ.pnt.,sxx,syy,szz,sxy,sxz,syz) for set EALL and time 2\n" +
                "23 4 5 5 5 0 -2D+00 0\n");
        SolidResults result = SolidResults.read(temp.getRoot());
        assertEquals(1, result.displacementCount);
        assertEquals(7, result.displacements.get(0).nodeId);
        assertEquals(0, result.displacements.get(0).mag, 0);
        assertEquals(2 * Math.sqrt(3), result.stresses.get(0).vm, 1e-12);
        assertEquals(4, result.stresses.get(0).intPt);
    }

    @Test public void rejectsNonFiniteValues() throws Exception {
        write(".dat", "displacements (vx,vy,vz) for set NALL and time 1\n1 NaN 0 0\n");
        assertThrows(IOException.class, () -> SolidResults.read(temp.getRoot()));
    }

    @Test public void onlyLastCompleteDispBlockCanBeUsed() throws Exception {
        String template = " -4  DISP  4\n -1%10d%12.5E%12.5E%12.5E\n -3\n";
        String data = String.format(Locale.US, template, 1, 10., 0., 0.) +
                String.format(Locale.US, template, 8, -3., 4., 0.);
        File frd = write(".frd", data);
        SolidResults result = SolidResults.read(temp.getRoot());
        assertTrue(result.fromFrd);
        assertEquals(8, result.displacements.get(0).nodeId);
        assertEquals(5, result.displacements.get(0).mag, 0);
        write(".frd", data + " -4  DISP  4\n -1        10\n");
        assertThrows(IOException.class, () -> SolidResults.readFrd(frd));
    }

    @Test public void meshTypeAndBoundarySelectionsAreRespected() throws Exception {
        write("_raw.inp", "*NODE\n1,0,0,0\n2,1,0,0\n3,0,1,0\n4,0,0,1\n" +
                "*ELEMENT, TYPE=C3D4\n1,1,2,3,4\n*ELSET, ELSET=TEST\n1\n");
        File dir = temp.getRoot();
        assertEquals("Not specified", SolidPDFReportGenerator.parseSimulationSetup(dir).loadDesc);
        assertThrows(IOException.class, () -> SolidInpAssembler.assemble(dir, "job_solid", "Alloy",
                200000, 0, 1000, 1, "X_MIN", "X_MIN", "C3D8"));
        SolidInpAssembler.assemble(dir, "job_solid", "Alloy", 200000, 0, 1000, 1, "X_MIN", "X_MAX", "C3D8");
        SolidPDFReportGenerator.SimulationSetup setup = SolidPDFReportGenerator.parseSimulationSetup(dir);
        assertTrue(setup.elementType.startsWith("C3D4"));
        assertEquals("X_MIN -> X_MAX", setup.fixedDesc);
        assertTrue(setup.loadDesc.startsWith("1000.0 N"));
    }

    @Test public void interruptedJobsCannotBeExportedAsComplete() throws Exception {
        write(".dat", "displacements (vx,vy,vz) for set NALL and time 1\n1 1 2 3\n");
        assertTrue(SolidResults.pendingJob(temp.getRoot()).createNewFile());
        assertThrows(IOException.class, () -> SolidResults.read(temp.getRoot()));
    }
}
