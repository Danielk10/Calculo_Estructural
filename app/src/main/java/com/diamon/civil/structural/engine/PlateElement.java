package com.diamon.civil.structural.engine;

/**
 * Bilinear Mindlin plate in the XY plane. The nodal DOFs are w, Rx, Ry.
 * MITC4 interpolation ties the covariant transverse shears at the edge midpoints.
 * Use the same strain operators to assemble K and to recover the section resultants.
 */
final class PlateElement {
    private static final int[] X = {-1, 1, 1, -1}, Y = {-1, -1, 1, 1};
    private final StructuralModel.Node[] nodes;
    private final double[][] constitutive = new double[5][5];
    final int[] dofs;
    final StructuralModel.Panel panel;

    PlateElement(StructuralModel.Panel panel, StructuralModel.Node[] nodes, int[] dofs,
                 double t, double e, double nu) {
        this.panel = panel;
        this.nodes = nodes;
        this.dofs = dofs;
        double d = e * t * t * t / (12 * (1 - nu * nu));
        constitutive[0][0] = constitutive[1][1] = d;
        constitutive[0][1] = constitutive[1][0] = nu * d;
        constitutive[2][2] = (1 - nu) * d / 2;
        constitutive[3][3] = constitutive[4][4] = (5.0 / 6) * t * e / (2 * (1 + nu));
    }

    private double[] shear(int[] direction, int edge) {
        double[] row = new double[12];
        int[] across = direction == X ? Y : X;
        double dx = 0, dy = 0;
        for (int i = 0; i < 4; i++) {
            if (across[i] != edge) continue;
            double dn = direction[i] * 0.5;
            row[3*i] = dn;
            dx += nodes[i].x * dn;
            dy += nodes[i].y * dn;
        }
        for (int i = 0; i < 4; i++) {
            if (across[i] != edge) continue;
            row[3*i+1] = -dy * 0.5;
            row[3*i+2] = dx * 0.5;
        }
        return row;
    }

    private double strains(double xi, double eta, double[][] b) {
        double x1 = 0, y1 = 0, x2 = 0, y2 = 0;
        double[] n1 = new double[4], n2 = new double[4];
        for (int i = 0; i < 4; i++) {
            n1[i] = X[i] * (1 + Y[i]*eta) / 4;
            n2[i] = Y[i] * (1 + X[i]*xi) / 4;
            x1 += nodes[i].x * n1[i];
            y1 += nodes[i].y * n1[i];
            x2 += nodes[i].x * n2[i];
            y2 += nodes[i].y * n2[i];
        }
        double det = x1*y2 - x2*y1;
        if (!Double.isFinite(det) || Math.abs(det) < 1e-15)
            throw new IllegalArgumentException("Degenerate plate " + panel.id);
        for (int i = 0; i < 4; i++) {
            double nx = (y2*n1[i] - y1*n2[i]) / det;
            double ny = (x1*n2[i] - x2*n1[i]) / det;
            b[0][3*i+2] = nx;
            b[1][3*i+1] = -ny;
            b[2][3*i+2] = ny;
            b[2][3*i+1] = -nx;
        }
        double[] bottom = shear(X,-1), top = shear(X,1), left = shear(Y,-1), right = shear(Y,1);
        for (int j = 0; j < 12; j++) {
            double a = ((1-eta)*bottom[j] + (1+eta)*top[j]) / 2;
            double c = ((1-xi)*left[j] + (1+xi)*right[j]) / 2;
            b[3][j] = (y2*a - y1*c) / det;
            b[4][j] = (x1*c - x2*a) / det;
        }
        return det;
    }

    void assemble(double[][] k) {
        double sign = 0;
        for (int i = 0; i < 4; i++) {
            double det = strains(X[i], Y[i], new double[5][12]);
            if (sign * det < 0) throw new IllegalArgumentException("Invalid plate ordering " + panel.id);
            sign = Math.signum(det);
        }
        for (int q = 0; q < 4; q++) {
            double[][] b = new double[5][12];
            double weight = Math.abs(strains(X[q]/Math.sqrt(3), Y[q]/Math.sqrt(3), b));
            for (int i = 0; i < 12; i++) {
                for (int m = 0; m < 5; m++) {
                    double coefficient = 0;
                    for (int n = 0; n < 5; n++) coefficient += b[n][i]*constitutive[n][m];
                    for (int j = 0; j < 12; j++)
                        k[dofs[i]][dofs[j]] += weight * coefficient * b[m][j];
                }
            }
        }
    }

    StructuralBeamDatParser.PanelForces atCenter(double[] u) {
        double[][] b = new double[5][12];
        strains(0, 0, b);
        double[] r = new double[5];
        for (int m = 0; m < 5; m++)
            for (int n = 0; n < 5; n++)
                for (int j = 0; j < 12; j++)
                    r[m] += constitutive[m][n] * b[n][j] * u[dofs[j]] / 1000;
        StructuralBeamDatParser.PanelForces out = new StructuralBeamDatParser.PanelForces();
        out.panelId = panel.id;
        out.panelType = panel.elementType;
        out.Mx = r[0];
        out.My = r[1];
        out.Mxy = r[2];
        out.Vmax = Math.hypot(r[3], r[4]);
        return out;
    }
}
