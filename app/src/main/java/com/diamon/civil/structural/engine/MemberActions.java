package com.diamon.civil.structural.engine;

import java.util.ArrayList;
import java.util.List;
import java.util.TreeSet;

/** Section cuts in the local axes and sign convention of FrameAnalysisEngine. */
public final class MemberActions {
    private MemberActions() {}

    public static final class Cut {
        public final double x;
        public final boolean right;
        public final double n, v, m;

        Cut(double x, boolean right, double n, double v, double m) {
            this.x = x;
            this.right = right;
            this.n = n;
            this.v = v;
            this.m = m;
        }
    }

    /** Both limits at jumps, load boundaries, ends, midpoint and stationary points of N, V and M. */
    public static List<Cut> stations(StructuralModel model, StructuralModel.Element member,
                                     StructuralBeamDatParser.SectionForces end, double length) {
        if (!(length > 0)) throw new IllegalArgumentException("Invalid member length");
        List<StructuralModel.ElementPointLoad> points = new ArrayList<>(member.pointLoads);
        List<StructuralModel.ElementDistLoad> loads = new ArrayList<>(member.distLoads);
        for (StructuralModel.ElementPointLoad load : model.elementPointLoads) {
            if (load.elementId == member.id) points.add(load);
        }
        for (StructuralModel.ElementDistLoad load : model.elementDistLoads) {
            if (load.elementId == member.id) loads.add(load);
        }

        TreeSet<Double> breaks = new TreeSet<>(), jumps = new TreeSet<>();
        breaks.add(0.0);
        breaks.add(length / 2);
        breaks.add(length);
        for (StructuralModel.ElementPointLoad p : points) jumps.add(p.position * length);
        breaks.addAll(jumps);
        for (StructuralModel.ElementDistLoad w : loads) {
            breaks.add(w.startPos * length);
            breaks.add(w.endPos * length);
        }

        List<Cut> result = new ArrayList<>();
        double n = end.N, v = end.V2, m = end.M1;
        for (double x : breaks) {
            if (jumps.contains(x)) {
                result.add(new Cut(x, false, n, v, m));
                for (StructuralModel.ElementPointLoad p : points) {
                    if (x == p.position * length) {
                        n -= p.fx;
                        v += p.fy;
                        m += p.mz;
                    }
                }
            }
            result.add(new Cut(x, true, n, v, m));
            Double next = breaks.higher(x);
            if (next == null) break;
            double dx = next - x;
            double wx = 0, wy = 0, sx = 0, sy = 0;
            for (StructuralModel.ElementDistLoad w : loads) {
                double a = w.startPos * length, b = w.endPos * length;
                if (x < a || x >= b) continue;
                double gx = (w.wx2 - w.wx1) / (b - a), gy = (w.w2 - w.w1) / (b - a);
                wx += w.wx1 + gx * (x - a);
                wy += w.w1 + gy * (x - a);
                sx += gx;
                sy += gy;
            }
            // Within this interval N' = -wx, V' = wy and M' = -V.
            TreeSet<Double> offsets = new TreeSet<>();
            if (sx != 0) offsets.add(-wx / sx);
            if (sy != 0) {
                offsets.add(-wy / sy);
                double disc = wy * wy - 2 * sy * v;
                if (disc >= 0) {
                    double q = -wy - Math.copySign(Math.sqrt(disc), wy);
                    offsets.add(q / sy);
                    if (q != 0) offsets.add(2 * v / q);
                }
            } else if (wy != 0) {
                offsets.add(-v / wy);
            }
            for (double d : offsets) {
                if (d > 1e-10 * length && d < dx - 1e-10 * length) {
                    result.add(new Cut(x + d, true, n - d * (wx + d * sx / 2),
                            v + d * (wy + d * sy / 2), m - d * (v + d * (wy / 2 + d * sy / 6))));
                }
            }
            m -= dx * (v + dx * (wy / 2 + dx * sy / 6));
            v += dx * (wy + dx * sy / 2);
            n -= dx * (wx + dx * sx / 2);
        }
        return result;
    }
}
