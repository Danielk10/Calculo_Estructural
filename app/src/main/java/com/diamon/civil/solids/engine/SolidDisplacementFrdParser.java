package com.diamon.civil.solids.engine;

import java.io.File;
import java.io.IOException;

public class SolidDisplacementFrdParser {
    public static String parseAndSummarize(File frdFile) {
        try {
            SolidResults results = SolidResults.readFrd(frdFile);
            if (results.displacements.isEmpty()) return "WARNING: no displacements were extracted.";
            SolidResults.DispEntry peak = results.displacements.get(0);
            return "Nodes with displacement: " + results.displacementCount +
                    "\nNode with maximum displacement: " + peak.nodeId +
                    " -> [" + peak.ux + ", " + peak.uy + ", " + peak.uz + "]";
        } catch (IOException e) {
            return "Error parsing FRD: " + e.getMessage();
        }
    }
}
