package com.diamon.civil.solids.engine;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;

/** Peaks for one increment. Memory usage does not grow with the size of the mesh. */
public final class SolidResults {
    public static final class DispEntry implements Comparable<DispEntry> {
        public final int nodeId;
        public final double ux, uy, uz, mag;

        DispEntry(int nodeId, double x, double y, double z) {
            this.nodeId = nodeId;
            ux = x;
            uy = y;
            uz = z;
            mag = Math.hypot(Math.hypot(x, y), z);
        }

        @Override public int compareTo(DispEntry other) {
            return Double.compare(other.mag, mag);
        }
    }

    public static final class StressEntry implements Comparable<StressEntry> {
        public final int elemId, intPt;
        public final double sxx, syy, szz, vm;

        StressEntry(String[] fields) {
            elemId = Integer.parseInt(fields[0]);
            intPt = Integer.parseInt(fields[1]);
            sxx = number(fields[2]);
            syy = number(fields[3]);
            szz = number(fields[4]);
            double xy = number(fields[5]), xz = number(fields[6]), yz = number(fields[7]);
            double normal = Math.hypot(Math.hypot(sxx - syy, syy - szz), szz - sxx);
            vm = Math.hypot(normal / Math.sqrt(2), Math.sqrt(3) * Math.hypot(Math.hypot(xy, xz), yz));
        }

        @Override public int compareTo(StressEntry other) {
            return Double.compare(other.vm, vm);
        }
    }

    public final List<DispEntry> displacements = new ArrayList<>();
    public final List<StressEntry> stresses = new ArrayList<>();
    public int displacementCount;
    public boolean fromFrd;

    private static double number(String value) {
        double n = Double.parseDouble(value.trim().replace('D', 'E').replace('d', 'e'));
        if (!Double.isFinite(n)) throw new NumberFormatException("Non-finite result");
        return n;
    }

    private static <T extends Comparable<T>> void keepPeak(List<T> peaks, T value) {
        if (peaks.size() == 8 && value.compareTo(peaks.get(7)) >= 0) return;
        peaks.add(value);
        Collections.sort(peaks);
        if (peaks.size() > 8) peaks.remove(8);
    }

    private void add(DispEntry d) throws IOException {
        if (d.nodeId <= 0 || !Double.isFinite(d.mag)) throw new IOException("Invalid displacement");
        displacementCount++;
        keepPeak(displacements, d);
    }

    public static File pendingJob(File dir) {
        return new File(dir, "job_solid.pending");
    }

    public static SolidResults read(File dir) throws IOException {
        if (dir == null) throw new IOException("Missing work directory");
        if (pendingJob(dir).exists()) throw new IOException("Solid analysis did not complete");
        File dat = new File(dir, "job_solid.dat");
        File frd = new File(dir, "job_solid.frd");
        SolidResults result = dat.isFile() ? readDat(dat) : new SolidResults();
        // An independent FRD may be from a different time. Never fill in a partial DAT with it.
        if (result.displacements.isEmpty() && result.stresses.isEmpty() && frd.isFile()) {
            return readFrd(frd);
        }
        return result;
    }

    public static SolidResults readDat(File dat) throws IOException {
        SolidResults result = new SolidResults();
        double time = Double.NaN;
        int block = 0;
        try (BufferedReader reader = new BufferedReader(new FileReader(dat))) {
            String line;
            while ((line = reader.readLine()) != null) {
                line = line.trim();
                if (line.isEmpty()) continue;
                if (!Character.isDigit(line.charAt(0))) {
                    String header = line.toLowerCase(Locale.US);
                    block = 0;
                    if (header.startsWith("s t e p") || header.startsWith("increment ")) {
                        result = new SolidResults();
                        time = Double.NaN;
                    }
                    if (header.startsWith("displacements (")) block = 1;
                    if (header.startsWith("stresses (elem,")) block = 2;
                    int pos = header.lastIndexOf("and time");
                    if (pos >= 0) {
                        double next = number(header.substring(pos + 8));
                        if (time != next) result = new SolidResults();
                        time = next;
                    }
                    continue;
                }
                if (block == 0) continue;
                String[] f = line.split("\\s+");
                if (block == 1 && f.length == 4) {
                    result.add(new DispEntry(Integer.parseInt(f[0]), number(f[1]), number(f[2]), number(f[3])));
                } else if (block == 2 && f.length >= 8) {
                    StressEntry stress = new StressEntry(f);
                    if (stress.elemId <= 0 || stress.intPt <= 0 || !Double.isFinite(stress.vm)) {
                        throw new IOException("Invalid integration point stress");
                    }
                    keepPeak(result.stresses, stress);
                } else {
                    throw new IOException("Incomplete DAT result row");
                }
            }
        } catch (NumberFormatException invalid) {
            throw new IOException("Invalid DAT result", invalid);
        }
        return result;
    }

    public static SolidResults readFrd(File frd) throws IOException {
        SolidResults result = new SolidResults();
        result.fromFrd = true;
        boolean capture = false;
        try (BufferedReader reader = new BufferedReader(new FileReader(frd))) {
            String line;
            while ((line = reader.readLine()) != null) {
                if (line.startsWith(" -4")) {
                    if (capture) throw new IOException("Unterminated DISP block");
                    capture = line.substring(3).trim().startsWith("DISP ");
                    if (capture) {
                        result.displacements.clear();
                        result.displacementCount = 0;
                    }
                } else if (capture && line.startsWith(" -3")) {
                    capture = false;
                } else if (capture && line.startsWith(" -1")) {
                    if (line.length() < 49) throw new IOException("Truncated DISP record");
                    result.add(new DispEntry(Integer.parseInt(line.substring(3, 13).trim()),
                            number(line.substring(13, 25)), number(line.substring(25, 37)),
                            number(line.substring(37, 49))));
                }
            }
            if (capture) throw new IOException("Incomplete DISP block");
        } catch (NumberFormatException invalid) {
            throw new IOException("Invalid FRD result", invalid);
        }
        return result;
    }
}
